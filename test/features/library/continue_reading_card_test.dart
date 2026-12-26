import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/features/library/ui/continue_reading_card.dart';
import 'package:lingfer/shared/widgets/generated_book_cover.dart';
import 'package:lingfer/shared/widgets/selectable_action.dart';

void main() {
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('$platform resume and review have distinct actions at 200%', (
      tester,
    ) async {
      final events = <String>[];
      final book = Book(
        id: 'id',
        title: 'River bank 👩🏽‍💻',
        author: 'Ada 王',
        sourceType: 'pdf',
        filePath: 'id.pdf',
        addedAt: DateTime(2026),
        progressPercent: 0.335,
      );
      const count = 12457;
      final label = LingferStrings.dueReviewBadge(count);
      final resume = LingferShelfStrings.resumeLabel(
        book.title,
        book.author,
        '34%',
      );
      Future<void> show({
        int reviews = count,
        double scale = 2,
        double width = 245,
      }) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: LingferAppTheme.buildMaterialTheme(
              LingferThemeKind.light,
            ).copyWith(platform: platform),
            home: Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(
                  width: width,
                  child: MediaQuery(
                    data: MediaQueryData(
                      size: Size(width, 640),
                      textScaler: TextScaler.linear(scale),
                    ),
                    child: ContinueReadingCard(
                      book: book,
                      dueReviewCount: reviews,
                      onOpenBook: () => events.add('read'),
                      onOpenReview: () => events.add('review'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await show();
      expect(tester.takeException(), isNull);
      expect(find.byType(GeneratedBookCover), findsNothing);
      expect(find.bySemanticsLabel(resume), findsOneWidget);
      expect(find.bySemanticsLabel(label), findsOneWidget);
      expect(
        tester.getSize(find.byType(SelectableAction).last).height,
        greaterThanOrEqualTo(48),
      );
      expect(tester.getSize(find.text(label)).height, greaterThan(38));
      await tester.tap(find.text(label));
      await tester.pump();
      await tester.tap(find.text('34%'));
      await tester.pump();
      expect(events, ['review', 'read']);
      final enter = LogicalKeyboardKey.enter;
      for (final key in [
        LogicalKeyboardKey.tab,
        enter,
        LogicalKeyboardKey.tab,
        LogicalKeyboardKey.space,
      ]) {
        await tester.sendKeyEvent(key);
        await tester.pump();
      }
      expect(events, ['review', 'read', 'read', 'review']);
      await show(scale: 1, width: 390);
      expect(find.byType(GeneratedBookCover), findsOneWidget);
      expect(find.bySemanticsLabel(resume), findsOneWidget);
      expect(find.bySemanticsLabel(label), findsOneWidget);
      await tester.tap(find.byType(GeneratedBookCover));
      await tester.pump();
      expect(events.last, 'read');
      await show(reviews: 0, scale: 1, width: 320);
      expect(find.bySemanticsLabel(label), findsNothing);
      expect(find.byType(SelectableAction), findsOneWidget);
    });
  }
  testWidgets(
    'original artwork is decoded as one bounded, proportional preview',
    (tester) async {
      final temp = Directory.systemTemp.createTempSync('lingfer-preview');
      addTearDown(() => temp.deleteSync(recursive: true));
      final cover = File('${temp.path}/jacket.png');
      final recording = ui.PictureRecorder();
      ui.Canvas(recording).drawColor(const Color(0xff008070), ui.BlendMode.src);
      final picture = recording.endRecording();
      final data = await tester.runAsync(() async {
        final large = await picture.toImage(1800, 2400);
        final bytes = await large.toByteData(format: ui.ImageByteFormat.png);
        large.dispose();
        return bytes!.buffer.asUint8List();
      });
      picture.dispose();
      cover.writeAsBytesSync(data!);
      Future<void> draw(double width, String path) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Center(
              child: SizedBox(
                width: width,
                child: GeneratedBookCover(
                  title: 'A Winter Tale',
                  coverPath: path,
                  sourceType: 'pdf',
                ),
              ),
            ),
          ),
        );
        for (var i = 0; i < 150; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump();
          if (find.byType(RawImage).evaluate().isEmpty ||
              tester.widget<RawImage>(find.byType(RawImage)).image != null) {
            break;
          }
        }
      }

      await draw(102, cover.path);
      final first =
          tester.widget<Image>(find.byType(Image)).image as ResizeImage;
      final image = tester.widget<RawImage>(find.byType(RawImage)).image!;
      expect(image.height, lessThanOrEqualTo(first.height!));
      expect(image.width, lessThanOrEqualTo(first.width!));
      expect(image.width / image.height, closeTo(0.75, .01));
      expect(image.width, lessThan(512));
      await draw(103, cover.path);
      final next =
          tester.widget<Image>(find.byType(Image)).image as ResizeImage;
      expect(next, first);
      expect(find.text(LingferStrings.pdfCornerBadge), findsOneWidget);
      final broken = File('${temp.path}/bad.img')..writeAsBytesSync([1, 2, 3]);
      for (final path in [broken.path, '${temp.path}/missing.png']) {
        await draw(190, path);
        expect(find.byType(RawImage), findsNothing);
        expect(find.text('A Winter Tale'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );
}
