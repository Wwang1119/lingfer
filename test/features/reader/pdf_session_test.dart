import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/features/importer/data/pdf_importer.dart';
import 'package:lingfer/features/importer/domain/pdf_page_layout.dart';
import 'package:lingfer/features/lexicon/data/lexicon_repository.dart';
import 'package:lingfer/features/lexicon/domain/lexicon_models.dart';
import 'package:lingfer/features/reader/domain/pdf_page_gloss_controller.dart';
import 'package:lingfer/features/reader/ui/pdf_native_reader_view.dart';

class _Importer extends PdfImporter {
  final layouts = <String, Completer<PdfPageLayoutData>>{};
  int renders = 0;
  bool fail = false;
  bool failDocument = false;

  @override
  Future<List<PdfPageDimension>> getDocumentPageSizes(String path) async =>
      failDocument
      ? throw StateError('unavailable')
      : List.filled(200, const PdfPageDimension(width: 600, height: 850));

  @override
  Future<Uint8List?> renderPagePng({
    required String path,
    required int pageIndex,
    double width = 1080,
  }) async {
    renders++;
    if (fail) return null;
    return base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4//8/AAX+Av4N70a4AAAAAElFTkSuQmCC',
    );
  }

  @override
  Future<PdfPageLayoutData> extractPageLayout({
    required String path,
    required int pageIndex,
    String languageCode = 'en',
  }) async {
    if (layouts[languageCode] case final waiter?) return waiter.future;
    return _layout(languageCode, pageIndex);
  }
}

PdfPageLayoutData _layout(String language, [int page = 0]) =>
    PdfPageLayoutData(pageIndex: page, pageText: language, words: const []);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'a native image PDF stores empty anchors with real page numbers, never instructions',
    () async {
      const channel = MethodChannel('lingfer/test_pdf_original_only');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => {
          'pages': ['', null, '   '],
        },
      );
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      const importer = PdfImporter(
        channel: channel,
        forceNativeChannelForTesting: true,
      );
      final scan = await importer.parseFile(
        File('scanned.pdf'),
        fallbackTitle: 'Scan',
      );
      expect(scan.chapters.single.sourcePdfPages, [0, 1, 2]);
      expect(scan.chapters.single.paragraphs, ['', '', '']);
    },
  );

  test(
    'switching languages drops a late layout. Failed renders wait for explicit retry',
    () async {
      final importer = _Importer()..fail = true;
      final slow = importer.layouts['en'] = Completer<PdfPageLayoutData>();
      final ctrl = PdfPageGlossController(
        pdfPath: 'scan.pdf',
        pdfImporter: importer,
        fallbackParagraphs: const [],
      );
      addTearDown(ctrl.dispose);
      await ctrl.initDocumentSizes();
      var updates = 0;
      Future<void> request(int page) async {
        await ctrl.ensurePageLoaded(page, onUpdated: () => updates++);
        await Future<void>.delayed(Duration.zero);
      }

      await request(0);
      expect(ctrl.failedToRender(0), isTrue);
      await request(0);
      expect(importer.renders, 1);
      ctrl.updateLanguageCode('fr');
      ctrl.retryPage(0);
      importer.fail = false;
      await request(0);
      expect(ctrl.cachedPageLayout(0)!.pageText, 'fr');
      expect(ctrl.cachedPagePng(0), isNotNull);
      final snapshot = updates;
      slow.complete(_layout('en'));
      await Future<void>.delayed(Duration.zero);
      expect(updates, snapshot);
      expect(ctrl.cachedPageLayout(0)!.pageText, 'fr');
      for (var i = 1; i <= 15; i++) {
        await request(i);
      }
      expect(ctrl.cachedPageLayout(0), isNull);
      expect(ctrl.cachedPagePng(0), isNull);
      expect(ctrl.cachedPageLayout(15), isNotNull);
      expect(ctrl.cachedPagePng(15), isNotNull);
      ctrl.setDisplayRange(16, 24);
      for (var i = 16; i <= 24; i++) {
        await request(i);
      }
      for (var i = 16; i <= 24; i++) {
        expect(ctrl.cachedPagePng(i), isNotNull);
      }
      ctrl.setDisplayRange(40, 42);
      expect(ctrl.cachedPagePng(16), isNull);
    },
  );

  test('missing native dimensions require a verified page count', () async {
    const channel = MethodChannel('lingfer/test_sizes_fallback');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const importer = PdfImporter(
      channel: channel,
      forceNativeChannelForTesting: true,
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    int? count;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'getPageCount') return count;
      throw PlatformException(code: 'NOT_OPEN');
    });
    expect(await importer.getDocumentPageSizes('broken.pdf'), isEmpty);
    count = 11;
    expect(await importer.getDocumentPageSizes('legacy.pdf'), hasLength(11));
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => [
        {'width': double.nan, 'height': 12},
        {'width': 720, 'height': 540},
      ],
    );
    final dimensions = await importer.getDocumentPageSizes('legacy.pdf');
    expect(dimensions.first.aspectRatio.isFinite, isTrue);
    expect(dimensions.last.aspectRatio, closeTo(4 / 3, .001));
  });

  testWidgets(
    'failed document has no phantom progress, retry preserves original page and fraction',
    (tester) async {
      final importer = _Importer()..failDocument = true;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(680, 310);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final locations = <(int, double)>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [pdfImporterProvider.overrideWithValue(importer)],
          child: MaterialApp(
            theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.light),
            home: Scaffold(
              body: PdfNativeReaderView(
                pdfPath: 'test.pdf',
                initialProgressPercent: .25,
                jumpToPageRequest: 93,
                initialPageFraction: .36,
                fallbackParagraphs: const [],
                userLevel: 3,
                density: GlossDensity.medium,
                glossEnabled: true,
                knownLemmas: const {},
                vocabLemmas: const {},
                lexicon: InMemoryLexiconDataSource(),
                onLocationChanged: (i, f, _, _) => locations.add((i, f)),
                onCenterTap: () {},
                onWordTap: (_, _) {},
                onPassageSelected: (_, _, {required openGuideTab}) {},
                onReflow: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(locations, isEmpty);
      expect(find.text(LingferReaderStrings.cannotOpenPdf), findsOneWidget);
      expect(find.text(LingferStrings.pdfSwitchToReflow), findsOneWidget);
      expect(find.text(LingferReaderStrings.returnToShelf), findsOneWidget);
      importer.failDocument = false;
      await tester.ensureVisible(find.text(LingferStrings.retry));
      await tester.tap(find.text(LingferStrings.retry));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(locations, isNotEmpty);
      for (final current in locations) {
        expect(current.$1, 93);
        expect(current.$2, closeTo(.36, .005));
      }
    },
  );

  testWidgets(
    'original PDF resumes the same physical page fraction through resize',
    (tester) async {
      final importer = _Importer();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(375, 800);
      addTearDown(tester.view.reset);
      var page = -1;
      var fraction = -1.0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [pdfImporterProvider.overrideWithValue(importer)],
          child: MaterialApp(
            theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.dark),
            home: Scaffold(
              body: PdfNativeReaderView(
                pdfPath: 'test.pdf',
                initialProgressPercent: .1,
                jumpToPageRequest: 80,
                initialPageFraction: .42,
                fallbackParagraphs: const [],
                userLevel: 3,
                density: GlossDensity.medium,
                glossEnabled: true,
                knownLemmas: const {},
                vocabLemmas: const {},
                lexicon: InMemoryLexiconDataSource(),
                onLocationChanged: (i, f, _, _) {
                  page = i;
                  fraction = f;
                },
                onCenterTap: () {},
                onWordTap: (_, _) {},
                onPassageSelected: (_, _, {required openGuideTab}) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(page, 80);
      expect(fraction, closeTo(.42, .005));
      tester.view.physicalSize = const Size(790, 370);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(page, 80);
      expect(fraction, closeTo(.42, .005));
      expect(importer.renders, lessThan(12));
    },
  );
}
