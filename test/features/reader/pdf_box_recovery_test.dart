import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/features/importer/domain/pdf_page_layout.dart';
import 'package:lingfer/features/reader/domain/pdf_region_ocr.dart';
import 'package:lingfer/features/reader/domain/pdf_selection_state.dart';
import 'package:lingfer/features/reader/ui/pdf_page_overlay_painter.dart';
import 'package:lingfer/features/reader/ui/selection_floating_capsule.dart';

const _channel = MethodChannel('lingfer/vision_ocr');
const _page = Size(300, 480);

Future<Uint8List> _picture() async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawColor(const ui.Color(0xFFFFFFFF), ui.BlendMode.src);
  final picture = recorder.endRecording();
  final image = await picture.toImage(100, 200);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return Uint8List.sublistView(data!);
}

void _draw(PdfPageSelectionState selection) {
  selection.enterMarqueeArmed();
  selection.handlePointerDown(const Offset(23, 25), _page, null);
  selection.handlePointerMove(const Offset(88, 120), _page, null);
  selection.handlePointerUp(_page);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(_channel, null));

  test('crop does not borrow nearby text at the bottom-right edge', () async {
    final png = await _picture();
    final bytes = await PdfRegionOcr.crop(
      png,
      const Rect.fromLTRB(.99, .98, 1.04, 1.04),
    );
    final codec = await ui.instantiateImageCodec(bytes!);
    final crop = (await codec.getNextFrame()).image;
    expect(crop.width, 1);
    expect(crop.height, 4);
    crop.dispose();
    codec.dispose();
    expect(
      await PdfRegionOcr.crop(png, const Rect.fromLTRB(1, 1, 2, 2)),
      isNull,
    );
  });

  test(
    'a late OCR callback cannot change a new selection with identical bounds',
    () async {
      final png = await _picture();
      final requested = <String>[];
      final files = <File>[];
      final started = Completer<void>(), finish = Completer<String>();
      messenger.setMockMethodCallHandler(_channel, (call) async {
        requested.add(call.arguments['language'] as String);
        files.add(File(call.arguments['path'] as String));
        if (files.length == 1) {
          started.complete();
          return finish.future;
        }
        return '日本\n語';
      });
      final selection = PdfPageSelectionState();
      _draw(selection);
      final first = selection.evaluateMarquee(
        layout: null,
        pagePngBytes: png,
        languageCode: 'zh',
      );
      await started.future.timeout(const Duration(seconds: 3));
      expect(files.single.existsSync(), isTrue);
      expect(selection.isEvaluatingBox, isTrue);
      _draw(selection);
      await selection.evaluateMarquee(
        layout: null,
        pagePngBytes: png,
        languageCode: 'ja',
      );
      expect(selection.boxExtractedText, '日本語');
      finish.complete('旧结果');
      await first;
      expect(selection.boxExtractedText, '日本語');
      expect(selection.boxUsedOcr, isTrue);
      expect(requested, ['zh', 'ja']);
      for (final file in files) {
        expect(file.parent.existsSync(), isFalse);
      }
    },
  );

  test(
    'unavailable recognizer clears the temporary file and never leaks a path',
    () async {
      final png = await _picture();
      File? temp;
      messenger.setMockMethodCallHandler(_channel, (call) async {
        temp = File(call.arguments['path'] as String);
        throw PlatformException(
          code: 'UNSUPPORTED_LANGUAGE',
          details: temp!.path,
        );
      });
      final selection = PdfPageSelectionState();
      _draw(selection);
      final notice = await selection.evaluateMarquee(
        layout: null,
        pagePngBytes: png,
        languageCode: 'ja',
      );
      expect(notice, LingferReaderStrings.ocrUnsupported);
      expect(temp!.parent.existsSync(), isFalse);
      expect(selection.isEvaluatingBox, isFalse);
      expect(selection.boxExtractedText, isEmpty);
    },
  );

  testWidgets(
    'cancelled pointer never evaluates and an empty box offers redraw',
    (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      bool active = false, locked = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.light),
          home: Scaffold(
            body: SizedBox(
              width: _page.width,
              height: _page.height,
              child: PdfInteractivePageSurface(
                pageIndex: 0,
                totalPages: 1,
                pageSize: _page,
                visibleLeftInPage: 0,
                visibleTopInPage: 0,
                visibleWidth: _page.width,
                pngBytes: null,
                layout: const PdfPageLayoutData(
                  pageIndex: 0,
                  pageText: '',
                  words: [],
                ),
                overlays: const [],
                selectedWordIndex: null,
                onSelectionDragChanged: (value) => locked = value,
                onActiveSelectionChanged: (value, _) => active = value,
                onDoubleTapLocal: (_) {},
                onTapLocal: (_, _) {},
                onPassageSelected: (_, {required openGuideTab}) =>
                    fail('No selection'),
              ),
            ),
          ),
        ),
      );
      Future<TestGesture> begin() async {
        await tester.tap(find.byKey(const Key('pdf_no_text_layer_hint')));
        await tester.pump();
        expect(active, isTrue);
        expect(locked, isTrue);
        final drag = await tester.startGesture(const Offset(40, 220));
        await drag.moveTo(const Offset(245, 365));
        await tester.pump();
        return drag;
      }

      final first = await begin();
      await first.cancel();
      await tester.pump();
      expect(active, isFalse);
      expect(locked, isFalse);
      expect(find.byType(SelectionFloatingCapsule), findsNothing);
      final second = await begin();
      await second.up();
      await tester.pump();
      expect(find.text(LingferReaderStrings.emptyBox), findsOneWidget);
      expect(find.text(LingferStrings.passageTranslationTab), findsNothing);
      await tester.tap(find.text(LingferReaderStrings.reselect));
      await tester.pump();
      expect(
        find.textContaining(LingferStrings.boxSelectArmedHint),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(active, isFalse);
      expect(locked, isFalse);
    },
  );
}
