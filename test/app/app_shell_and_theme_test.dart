import 'dart:convert';

import 'package:flutter/cupertino.dart';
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
import 'package:lingfer/features/reader/domain/reading_mode.dart';
import 'package:lingfer/features/reader/ui/passage_comprehension_sheet.dart';
import 'package:lingfer/features/reader/ui/reader_toolbar.dart';
import 'package:lingfer/features/reader/ui/selection_floating_capsule.dart';

void main() {
  testWidgets('three bottom tabs switch cleanly and theme updates live', (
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

    // Library tab is shown initially
    expect(find.text(LingferStrings.emptyLibraryTitle), findsOneWidget);

    // Switch to Vocab tab
    await tester.tap(find.text(LingferStrings.tabVocab));
    await tester.pumpAndSettle();
    expect(find.text(LingferStrings.noVocabTitle), findsOneWidget);

    // Switch to Settings tab
    await tester.tap(find.text(LingferStrings.tabSettings));
    await tester.pumpAndSettle();
    expect(find.text(LingferStrings.readingLanguageSetting), findsOneWidget);
    expect(find.text(LingferStrings.myLevelSetting), findsOneWidget);
    expect(find.text(LingferStrings.myLevelSettingHint), findsOneWidget);
    expect(find.text(LingferStrings.exportUsageStats), findsNothing);

    // Switching reading language to 日语 collapses English-only exam rows cleanly
    await tester.tap(find.text(LingferStrings.langJapanese));
    await tester.pumpAndSettle();
    expect(find.text(LingferStrings.myLevelSetting), findsNothing);
    expect(find.text(LingferStrings.nonEnglishSettingHint), findsOneWidget);

    // Switch back to 英语 restores exam level rows intact + dynamic density/mode footnotes
    await tester.tap(find.text(LingferStrings.langEnglish));
    await tester.pumpAndSettle();
    expect(find.text(LingferStrings.myLevelSetting), findsOneWidget);
    expect(find.text(LingferStrings.densityMediumHint), findsOneWidget);
    expect(find.text(LingferStrings.modeAutoHint), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text(LingferStrings.modeStudy),
      80,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(LingferStrings.modeStudy));
    await tester.pumpAndSettle();
    expect(find.text(LingferStrings.modeStudyHint), findsOneWidget);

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

    // Tap the top-right '+' button to open the Phase E rounded AddContentSheet drawer
    await tester.tap(find.byIcon(CupertinoIcons.add));
    await tester.pumpAndSettle();

    expect(find.text(LingferStrings.addReadingContentTitle), findsOneWidget);
    expect(find.text(LingferStrings.addDocCardTitle), findsOneWidget);
    expect(find.text(LingferStrings.addOcrCardTitle), findsOneWidget);
    expect(find.text(LingferStrings.addCatalogCardTitle), findsOneWidget);

    // Tap OCR card to inspect longitudinal Camera / Photos sub-cards
    await tester.tap(find.text(LingferStrings.addOcrCardTitle));
    await tester.pumpAndSettle();
    expect(find.text(LingferStrings.importFromCamera), findsOneWidget);
    expect(find.text(LingferStrings.importFromPhotos), findsOneWidget);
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
}
