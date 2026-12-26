import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/features/library/ui/photo_selection_preview_sheet.dart';
import 'package:lingfer/features/library/ui/scan_confirmation.dart';
import 'package:lingfer/features/settings/data/reading_prefs.dart';

import 'capture.dart';

Future<void> _makePage(File path, int index) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  final paper = [0xfffaf4dd, 0xfff4f7fb, 0xfffdfdfd][index];
  canvas.drawColor(ui.Color(paper), ui.BlendMode.src);
  final pen = Paint()..color = const Color(0xff354859);
  canvas.drawRect(const Rect.fromLTWH(80, 114, 296, 20), pen);
  for (var i = 0; i < 24; i++) {
    final y = 220 + i * 32.0;
    canvas.drawRect(
      Rect.fromLTWH(80, y, (i + index) % 6 == 0 ? 372 : 636, 7),
      pen,
    );
  }
  final picture = recorder.endRecording();
  final image = await picture.toImage(800, 1112);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  await path.writeAsBytes(data!.buffer.asUint8List());
  image.dispose();
  picture.dispose();
}

void main() {
  setUpAll(preparePreviewFonts);
  for (final (name, platform, size, scale) in [
    ('phone', TargetPlatform.iOS, const Size(390, 812), 1.0),
    ('fold', TargetPlatform.android, const Size(320, 630), 1.55),
    ('wide', TargetPlatform.android, const Size(730, 324), 2.0),
  ]) {
    testWidgets('photo preview $name', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      final temp = Directory.systemTemp.createTempSync('lingfer_preview_');
      addTearDown(() => temp.deleteSync(recursive: true));
      final files = [
        for (var i = 0; i < 3; i++) File('${temp.path}/page-$i.png'),
      ];
      await tester.runAsync(() async {
        for (var i = 0; i < files.length; i++) {
          await _makePage(files[i], i);
        }
      });
      final append = platform == TargetPlatform.android;
      await tester.pumpWidget(
        RepaintBoundary(
          key: previewBoundary,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: LingferAppTheme.buildMaterialTheme(
              append ? LingferThemeKind.sepia : LingferThemeKind.light,
            ).copyWith(platform: platform),
            builder: (ctx, child) => MediaQuery(
              data: MediaQuery.of(
                ctx,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => PhotoSelectionPreviewSheet.show(
                    context: context,
                    initialPaths: files.map((f) => f.path).toList(),
                    append: append,
                    notice: scanLanguageNotice(ReadingLanguage.english, true),
                  ),
                  child: const Text('...'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('...'));
      await tester.pumpAndSettle();
      // Disk reads and codecs need real IO and Flutter frames.
      final thumbnails = find.descendant(
        of: find.byKey(const Key('p1_photo_preview_sheet')),
        matching: find.byType(RawImage),
      );
      bool allLoaded() =>
          tester
              .widgetList<RawImage>(thumbnails)
              .where((view) => view.image != null)
              .length ==
          files.length;
      for (var tick = 0; tick < 40 && !allLoaded(); tick++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump();
      }
      expect(allLoaded(), isTrue);
      for (final view in tester.widgetList<RawImage>(thumbnails)) {
        expect(view.image!.width, lessThanOrEqualTo(118));
        expect(view.image!.height, lessThanOrEqualTo(164));
      }
      await capture(tester, 'scan-$name');
      final confirm = find.byKey(const Key('p1_photo_preview_confirm'));
      await tester.ensureVisible(confirm);
      await tester.pumpAndSettle();
      expect(confirm.hitTestable(), findsOneWidget);
      await capture(tester, 'scan-end-$name');
    });
  }
}
