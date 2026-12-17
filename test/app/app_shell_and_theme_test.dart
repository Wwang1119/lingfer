import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingfer/app/app.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/features/importer/data/v1_migration_service.dart';
import 'package:lingfer/features/library/data/booklist_repository.dart';
import 'package:lingfer/features/importer/domain/pdf_xy_cut.dart';
import 'package:lingfer/features/reader/domain/pdf_page_gloss_controller.dart';
import 'package:lingfer/features/reader/domain/reading_mode.dart';
import 'package:lingfer/features/reader/ui/passage_comprehension_sheet.dart';
import 'package:lingfer/features/reader/ui/pdf_page_overlay_painter.dart';
import 'package:lingfer/features/reader/ui/pdf_selection_overlay_widgets.dart';
import 'package:lingfer/features/reader/ui/reader_toolbar.dart';
import 'package:lingfer/features/reader/ui/selection_floating_capsule.dart';

void main() {
  testWidgets('three bottom tabs switch cleanly and theme updates live', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          v1MigrationBannerProvider.overrideWith((_) async => 0),
          booklistCatalogProvider.overrideWith((_) async => const <BooklistItem>[]),
        ],
        child: const LingferApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Library tab is shown initially with editorial serif heading & continuous nav indicator
    expect(find.text(LingferStrings.emptyLibraryTitle), findsOneWidget);
    final navIndicator = find.byKey(const Key('floating_nav_sliding_indicator'));
    expect(navIndicator, findsOneWidget);
    final tab0Left = tester.getTopLeft(navIndicator).dx;

    // Switch to Vocab tab -> continuous nav pill glides smoothly to middle slot
    await tester.tap(find.text(LingferStrings.tabVocab));
    await tester.pumpAndSettle();
    expect(find.text(LingferStrings.noVocabTitle), findsOneWidget);
    final tab1Left = tester.getTopLeft(navIndicator).dx;
    expect(tab1Left, greaterThan(tab0Left));

    // Switch to Settings tab -> continuous nav pill glides smoothly to right slot
    await tester.tap(find.text(LingferStrings.tabSettings));
    await tester.pumpAndSettle();
    final tab2Left = tester.getTopLeft(navIndicator).dx;
    expect(tab2Left, greaterThan(tab1Left));
    expect(find.text(LingferStrings.readingLanguageSetting), findsOneWidget);
    expect(find.text(LingferStrings.myLevelSetting), findsOneWidget);
    expect(find.text(LingferStrings.myLevelSettingHint), findsOneWidget);
    expect(find.text(LingferStrings.exportUsageStats), findsNothing);

    // Switching reading language via the R3 source-language picker to 日语 collapses English-only rows cleanly
    await tester.tap(find.byKey(const Key('settings_source_language_row')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(LingferStrings.langJapanese));
    await tester.pumpAndSettle();
    expect(find.text(LingferStrings.myLevelSetting), findsNothing);
    expect(find.text(LingferStrings.nonEnglishSettingHint), findsOneWidget);

    // Switch back to 英语 restores level/density/mode rows + concise 自动 rule + shared sample
    await tester.tap(find.byKey(const Key('settings_source_language_row')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(LingferStrings.langEnglish));
    await tester.pumpAndSettle();
    expect(find.text(LingferStrings.myLevelSetting), findsOneWidget);
    expect(find.text(LingferStrings.settingsDensityMedium), findsOneWidget);
    expect(find.text(LingferStrings.modeAutoHint), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text(LingferStrings.modeStudy),
      80,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(LingferStrings.modeStudy));
    await tester.pumpAndSettle();
    expect(find.text(LingferStrings.modeAutoHint), findsNothing);
    expect(
      find.byKey(const Key('settings_interactive_sample_paragraph')),
      findsOneWidget,
    );

    // Switch theme to Sepia and Dark
    await tester.scrollUntilVisible(
      find.text(LingferStrings.themeSepia),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(LingferStrings.themeSepia));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(LingferApp)),
    );
    expect(container.read(themeKindProvider), LingferThemeKind.sepia);

    await tester.tap(find.text(LingferStrings.themeDark));
    await tester.pumpAndSettle();
    expect(container.read(themeKindProvider), LingferThemeKind.dark);

    // Scroll down to Debug Component Gallery and verify all 6 base components render
    await tester.scrollUntilVisible(
      find.text(LingferStrings.debugComponentGallery),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(LingferStrings.debugComponentGallery));
    await tester.pumpAndSettle();
    expect(find.text('ubiquitous'), findsOneWidget);
    expect(find.text('Pride and Prejudice'), findsOneWidget);
    expect(find.text(LingferStrings.levelGre), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('Phase E: floating capsule nav and AddContentSheet rounded drawer work cleanly', (
    tester,
  ) async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          v1MigrationBannerProvider.overrideWith((_) async => 0),
          booklistCatalogProvider.overrideWith((_) async => const <BooklistItem>[]),
        ],
        child: const LingferApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Tap the top-right '+' button to open the P1 single-level 4-action menu
    await tester.tap(find.byIcon(CupertinoIcons.add));
    await tester.pumpAndSettle();

    expect(find.text(LingferStrings.p1ImportFile), findsOneWidget);
    expect(find.text(LingferStrings.p1CameraOcr), findsOneWidget);
    expect(find.text(LingferStrings.p1PickPhotos), findsOneWidget);
    expect(find.text(LingferStrings.p1CuratedBooks), findsOneWidget);
    expect(
      find.byKey(const Key('p1_catalog_section_divider')),
      findsOneWidget,
    );
  });

  testWidgets('Stage G2/V2.6.1: Flattened SelectionFloatingCapsule renders [译文 | 导读 | 复制 | 框选] without ⋯ or clipping on Fold5 344dp outer width, and Option A hides mode pill on Native PDF', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(344 * 3, 800 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    var translated = false;
    var explained = false;
    var boxed = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.light),
        home: Scaffold(
          body: Stack(
            children: <Widget>[
              ReaderToolbarOverlay(
                visible: true,
                bookTitle: 'Test PDF',
                progressPercent: 0.4,
                glossEnabled: true,
                readingMode: ReadingMode.reading,
                isNativePdfView: true,
                onReadingModeChanged: (_) {},
                trailingAction: PdfModeTogglePill(
                  isOriginalLayout: true,
                  onChanged: (_) {},
                ),
                onBack: () {},
                onOpenToc: () {},
                onOpenTypography: () {},
                onToggleGloss: () {},
              ),
              Center(
                child: SelectionFloatingCapsule(
                  selectedText: 'Attention mechanisms allow modeling dependencies.',
                  onTranslate: () => translated = true,
                  onExplain: () => explained = true,
                  onEnterBoxSelect: () => boxed = true,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Option A: Native PDF top bar shows [原版 | 重排] ONLY, hiding [阅读 ▾] mode capsule!
    expect(find.byType(ReadingModeCapsuleButton), findsNothing);
    expect(find.text(LingferStrings.pdfModeOriginal), findsOneWidget);
    expect(find.text(LingferStrings.pdfModeReflow), findsOneWidget);

    // Flattened single-row capsule: [译文 | 导读 | 复制 | 框选], no '⋯'!
    expect(find.text(LingferStrings.passageTranslationTab), findsOneWidget);
    expect(find.text(LingferStrings.aiPassageGuide), findsOneWidget);
    expect(find.text(LingferStrings.copyText), findsOneWidget);
    expect(find.text(LingferStrings.boxSelectPdf), findsOneWidget);
    expect(find.text('⋯'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text(LingferStrings.passageTranslationTab));
    expect(translated, isTrue);
    await tester.tap(find.text(LingferStrings.aiPassageGuide));
    expect(explained, isTrue);
    await tester.tap(find.text(LingferStrings.boxSelectPdf));
    await tester.pumpAndSettle();
    expect(boxed, isTrue);
  });

  testWidgets('Stage G3: PassageComprehensionSheet dual-caches [译文 | 导读] and omits empty key_points', (
    tester,
  ) async {
    final db = AppDatabase.inMemory();
    addTearDown(() => tester.runAsync(db.close));

    final book = Book(
      id: 'b-sheet-1',
      title: 'Attention Paper',
      author: 'Vaswani',
      sourceType: 'pdf',
      filePath: '/tmp/paper.pdf',
      addedAt: DateTime(2026, 12, 7),
      progressPercent: 0,
    );
    const ch = Chapter(
      id: 'c-sheet-1',
      bookId: 'b-sheet-1',
      index: 0,
      title: 'Introduction',
    );
    await tester.runAsync(() async {
      await db.into(db.books).insert(book);
      await db.into(db.chapters).insert(ch);
    });

    var txCalls = 0;
    var guideCalls = 0;
    final mockSse = MockClient.streaming((req, bodyStream) async {
      final body =
          jsonDecode(await bodyStream.bytesToString()) as Map<String, dynamic>;
      final task = body['task'] as String;
      if (task == 'contextual_translate') {
        txCalls++;
        final payload =
            'data: {"delta":"{\\"translation_zh\\":\\"多头注意力 (multi-head attention) 提升并行表示能力。\\"}"}\n\ndata: [DONE]\n\n';
        return http.StreamedResponse(
          Stream<List<int>>.value(utf8.encode(payload)),
          200,
        );
      }
      guideCalls++;
      final payload =
          'data: {"delta":"{\\"core_meaning\\":\\"提出多头注意力并行子空间机制\\",\\"role_in_context\\":\\"在方法小节开头给出核心架构动机\\",\\"key_points\\":[]}"}\n\ndata: [DONE]\n\n';
      return http.StreamedResponse(
        Stream<List<int>>.value(utf8.encode(payload)),
        200,
      );
    });

    final ai = AiClient(
      vocabDao: db.vocabDao,
      httpClient: mockSse,
      proxyUrl: 'https://proxy.example.com',
      appSecret: 'sec',
      fixedInstallId: '550e8400-e29b-41d4-a716-446655440000',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          aiClientProvider.overrideWithValue(ai),
        ],
        child: MaterialApp(
          theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.light),
          home: Scaffold(
            body: PassageComprehensionSheet(
              book: book,
              chapters: const <Chapter>[ch],
              selectedText:
                  'Multi-head attention improves parallel subspace representation.',
              readingMode: ReadingMode.reading,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('多头注意力 (multi-head attention)'), findsOneWidget);
    // P1-3 (R15): [学术 / 文学] segmented pill is removed; subtle corner link appears instead!
    expect(find.text(LingferStrings.guideStyleAcademic), findsNothing);
    expect(find.text(LingferStrings.switchToNovelLens), findsOneWidget);
    expect(txCalls, 1);
    expect(guideCalls, 0);

    // Switch to [导读] tab -> fetches once and omits empty [指代与难点] card!
    await tester.tap(find.text(LingferStrings.aiPassageGuide));
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    expect(find.text('提出多头注意力并行子空间机制'), findsOneWidget);
    expect(find.text(LingferStrings.guideSectionKeyPoints), findsNothing);
    expect(guideCalls, 1);

    // Switch back to [译文] and back to [导读] -> zero additional network requests!
    await tester.tap(find.text(LingferStrings.passageTranslationTab));
    await tester.pumpAndSettle();
    await tester.tap(find.text(LingferStrings.aiPassageGuide));
    await tester.pumpAndSettle();
    expect(txCalls, 1);
    expect(guideCalls, 1);

    // Tap corner link `换成小说视角` -> flips link to `换成论文视角` and fetches literary guide!
    await tester.tap(find.text(LingferStrings.switchToNovelLens));
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    expect(find.text(LingferStrings.switchToPaperLens), findsOneWidget);
    expect(guideCalls, 2);
  });

  testWidgets(
    'V2.7.0 continuous 2x zoomed & right-column panned PDF stream hit-tests right-column words and centers capsule in viewport',
    (tester) async {
      final layout = PdfXyCutAnalyzer.analyze(
        pageIndex: 0,
        rawWords: const <RawPdfWord>[
          RawPdfWord(surface: 'leftWord', x: 0.10, y: 0.18, w: 0.12, h: 0.04),
          RawPdfWord(surface: 'rightAlpha', x: 0.70, y: 0.18, w: 0.10, h: 0.04),
          RawPdfWord(surface: 'rightBeta', x: 0.82, y: 0.18, w: 0.10, h: 0.04, trailingPunct: '.'),
        ],
      );

      int? tappedPage;
      Offset? tappedLocalPos;
      final onePxPng = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=',
      );

      // 400px wide viewport viewing two continuous 2.0x zoomed pages (scaledWidth = 800, scaledHeight = 320)
      // panned horizontally to the right column (effectivePanX = -400 -> visible x in page is [400..800])!
      await tester.pumpWidget(
        MaterialApp(
          theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.light),
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 400,
                height: 600,
                child: ListView.builder(
                  itemCount: 2,
                  itemExtentBuilder: (i, _) => 320.0 + (i == 0 ? 6.0 : 0.0),
                  itemBuilder: (_, pageIdx) => PdfZoomedPageSlot(
                    viewportWidth: 400,
                    scaledWidth: 800,
                    scaledHeight: 320,
                    effectivePanX: -400,
                    bottomGap: pageIdx == 0 ? 6.0 : 0.0,
                    child: PdfInteractivePageSurface(
                      pageIndex: pageIdx,
                      totalPages: 2,
                      pageSize: const Size(800, 320),
                      visibleLeftInPage: 400,
                      visibleTopInPage: 0,
                      visibleWidth: 400,
                      pngBytes: onePxPng,
                      layout: layout,
                      overlays: const <PdfWordOverlayItem>[],
                      selectedWordIndex: null,
                      onSelectionDragChanged: (_) {},
                      onActiveSelectionChanged: (_, _) {},
                      onDoubleTapLocal: (_) {},
                      onTapLocal: (pos, _) {
                        tappedPage = pageIdx;
                        tappedLocalPos = pos;
                      },
                      onPassageSelected: (_, {required openGuideTab}) {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Right-column word `rightAlpha` has normalized center (0.75, 0.20) -> page local (600, 64).
      // With effectivePanX = -400, Page 1 (2nd page, top = 326) renders `rightAlpha` at screen (200, 326 + 64 = 390)!
      const page1RightWordScreenPos = Offset(200, 390);
      await tester.tapAt(page1RightWordScreenPos);
      await tester.pump(const Duration(milliseconds: 350));

      expect(tappedPage, 1);
      expect(tappedLocalPos, isNotNull);
      expect(tappedLocalPos!.dx, closeTo(600.0, 1.0));
      expect(tappedLocalPos!.dy, closeTo(64.0, 1.0));

      // Long-press `rightAlpha` on Page 1 -> selects right-column paragraph and centers capsule within [0..400] screen viewport!
      final gesture = await tester.startGesture(page1RightWordScreenPos);
      await tester.pump(const Duration(milliseconds: 380));
      await gesture.up();
      await tester.pumpAndSettle();

      expect(find.byType(SelectionFloatingCapsule), findsOneWidget);
      expect(find.textContaining('已接第'), findsNothing);
      final capsuleRect = tester.getRect(find.byType(SelectionFloatingCapsule));
      expect(capsuleRect.left, greaterThanOrEqualTo(0.0));
      expect(capsuleRect.right, lessThanOrEqualTo(400.0));
    },
  );
}
