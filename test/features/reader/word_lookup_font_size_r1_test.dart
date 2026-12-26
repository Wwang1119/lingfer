import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/features/lexicon/data/lexicon_repository.dart';
import 'package:lingfer/features/lexicon/domain/gloss_selector.dart';
import 'package:lingfer/features/lexicon/domain/lexicon_models.dart';
import 'package:lingfer/features/reader/domain/pdf_continuous_zoom_controller.dart';
import 'package:lingfer/features/reader/domain/reading_mode.dart';
import 'package:lingfer/features/reader/ui/connected_word_lookup_sheet.dart';
import 'package:lingfer/features/reader/ui/glossed_paragraph_text.dart';
import 'package:lingfer/features/reader/ui/paragraph_translation_block.dart';
import 'package:lingfer/features/reader/ui/reader_sheets.dart';
import 'package:lingfer/features/reader/ui/word_lookup_sheet.dart';
import 'package:lingfer/features/settings/data/reading_prefs.dart';
import 'package:lingfer/features/settings/ui/settings_cards.dart';
import 'package:lingfer/shared/widgets/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _kAcademicSentence =
    'The difference was statistically significant across repeated double-blind '
    'trials, whereas daily baseline fluctuations remained negligible.';

const LexiconEntry _kLongSignificantEntry = LexiconEntry(
  word: 'significant',
  phonetic: 'sɪɡˈnɪfɪkənt',
  level: 4,
  frq: 1120,
  shortZh: '显著的',
  fullZh:
      'adj. 统计显著的；有重大意义的；相当数量的；值得注意的；\n'
      '意味深长的；非偶然的；重要的；显著体现特征的；\n'
      '（在实验或抽样检验中）不太可能仅由随机误差导致的；\n'
      'n. 有意义的事物；象征性的符号与标记；\n'
      '补充义项：学术论文中多指统计显著，日常语境常译为重要。',
);

const LexiconEntry _kLongLemmaEntry = LexiconEntry(
  word: 'counterintuitively',
  phonetic: 'ˌkaʊntərɪnˈtjuːɪtɪvli',
  level: 7,
  frq: 18400,
  shortZh: '反直觉地',
  fullZh: 'adv. 反直觉地；与常识预期相反地；出乎意料地',
);

void main() {
  testWidgets(
    'R1: open ConnectedWordLookupSheet scales 16 -> 22 -> 16 live without truncation, preserves expansion state, keeps AI call count at 1, and persists preference',
    (tester) async {
      final semanticsHandle = tester.ensureSemantics();
      SharedPreferences.setMockInitialValues(<String, Object>{
        'lingfer.v2.reader_font_size': 16.0,
      });
      final prefs = await SharedPreferences.getInstance();
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      var aiCalls = 0;
      final mockHttp = MockClient((req) async {
        aiCalls += 1;
        return http.Response.bytes(
          utf8.encode(
            jsonEncode(<String, Object?>{
              'pos': 'adj.',
              'sense_zh': '统计显著的（非随机波动所致）',
              'note': '在假设检验语境中指观测差异不太可能仅由抽样随机误差产生。',
            }),
          ),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      });
      final ai = AiClient(
        vocabDao: db.vocabDao,
        httpClient: mockHttp,
        proxyUrl: 'https://proxy.example.com',
        appSecret: 'sec',
        fixedInstallId: '550e8400-e29b-41d4-a716-446655440000',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            appDatabaseProvider.overrideWithValue(db),
            aiClientProvider.overrideWithValue(ai),
          ],
          child: MaterialApp(
            theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.light),
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) {
                  final p = ref.watch(readingPrefsProvider);
                  return Column(
                    children: <Widget>[
                      Text(
                        _kAcademicSentence,
                        key: const Key('host_body_text'),
                        style: TextStyle(fontSize: p.readerFontSize),
                      ),
                      ParagraphTranslationBlock(
                        isLoading: false,
                        translationText: '在重复双盲试验中，这一差异具有统计显著性。',
                        typography: p.typographyScale,
                        onCollapse: () {},
                        onRetry: () {},
                      ),
                      CupertinoButton(
                        key: const Key('open_lookup_btn'),
                        onPressed: () => LingferBottomSheetShell.show<void>(
                          context: context,
                          builder: (_) => ConnectedWordLookupSheet(
                            bookId: 'b-r1',
                            contextInfo: const TappedWordContext(
                              surface: 'significant',
                              lemma: 'significant',
                              sentence: _kAcademicSentence,
                              paragraphId: 'p-1',
                              entry: _kLongSignificantEntry,
                            ),
                            initiallySaved: false,
                            readingMode: ReadingMode.reading,
                            onMarkedKnown: () {},
                          ),
                        ),
                        child: const Text('Open'),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_lookup_btn')));
      await tester.pump();
      await tester.pumpAndSettle();

      expect(aiCalls, 1);

      // Expand dictionary section in ReadingMode.reading so all 4 text layers are visible
      await tester.tap(find.text(LingferStrings.expandDictSense));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('word_lookup_dict_text')), findsOneWidget);

      // Endpoint check at 16: A− is disabled, A＋ is enabled, semantics labels exposed
      final decFinder = find.byKey(const Key('word_lookup_font_decrease'));
      final incFinder = find.byKey(const Key('word_lookup_font_increase'));
      expect(
        tester.getSemantics(decFinder),
        matchesSemantics(
          label: LingferStrings.decreaseFontSizeSemantics,
          isButton: true,
          hasEnabledState: true,
          isEnabled: false,
        ),
      );
      expect(
        tester.getSemantics(incFinder),
        matchesSemantics(
          label: LingferStrings.increaseFontSizeSemantics,
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );

      final sense16Size = tester.getSize(
        find.byKey(const Key('word_lookup_context_sense')),
      );
      final note16Size = tester.getSize(
        find.byKey(const Key('word_lookup_context_note')),
      );
      final dict16Size = tester.getSize(
        find.byKey(const Key('word_lookup_dict_text')),
      );
      final sent16Size = tester.getSize(
        find.byKey(const Key('word_lookup_sentence_text')),
      );

      // Verify exact style sizes at 16 (`s = 16`, secondary = `14`) and zero truncation
      final dictWidget16 = tester.widget<Text>(
        find.byKey(const Key('word_lookup_dict_text')),
      );
      expect(dictWidget16.style?.fontSize, 16.0);
      expect(dictWidget16.maxLines, isNull);
      final dictRender16 = tester.renderObject<RenderParagraph>(
        find.byKey(const Key('word_lookup_dict_text')),
      );
      expect(dictRender16.didExceedMaxLines, isFalse);

      // Step 16 -> 18 -> 20 -> 22 while keeping the sheet open!
      await tester.tap(incFinder);
      await tester.pumpAndSettle();
      await tester.tap(incFinder);
      await tester.pumpAndSettle();
      await tester.tap(incFinder);
      await tester.pumpAndSettle();

      // At 22: A＋ is disabled, A− is enabled, AI call count is STILL 1, and dictionary stays expanded!
      expect(aiCalls, 1);
      expect(find.byKey(const Key('word_lookup_dict_text')), findsOneWidget);
      expect(
        tester.getSemantics(incFinder),
        matchesSemantics(
          label: LingferStrings.increaseFontSizeSemantics,
          isButton: true,
          hasEnabledState: true,
          isEnabled: false,
        ),
      );

      final dictWidget22 = tester.widget<Text>(
        find.byKey(const Key('word_lookup_dict_text')),
      );
      final senseWidget22 = tester.widget<Text>(
        find.byKey(const Key('word_lookup_context_sense')),
      );
      final noteWidget22 = tester.widget<Text>(
        find.byKey(const Key('word_lookup_context_note')),
      );
      expect(dictWidget22.style?.fontSize, 22.0);
      expect(senseWidget22.style?.fontSize, 22.0);
      expect(noteWidget22.style?.fontSize, 20.0);

      final sense22Size = tester.getSize(
        find.byKey(const Key('word_lookup_context_sense')),
      );
      final note22Size = tester.getSize(
        find.byKey(const Key('word_lookup_context_note')),
      );
      final dict22Size = tester.getSize(
        find.byKey(const Key('word_lookup_dict_text')),
      );
      final sent22Size = tester.getSize(
        find.byKey(const Key('word_lookup_sentence_text')),
      );

      expect(sense22Size.height, greaterThan(sense16Size.height));
      expect(note22Size.height, greaterThan(note16Size.height));
      expect(dict22Size.height, greaterThan(dict16Size.height));
      expect(sent22Size.height, greaterThan(sent16Size.height));
      final dictRender22 = tester.renderObject<RenderParagraph>(
        find.byKey(const Key('word_lookup_dict_text')),
      );
      expect(dictRender22.didExceedMaxLines, isFalse);

      // Step back 22 -> 20 -> 18 -> 16 -> sizes return to baseline, 0 extra AI requests
      await tester.tap(decFinder);
      await tester.pumpAndSettle();
      await tester.tap(decFinder);
      await tester.pumpAndSettle();
      await tester.tap(decFinder);
      await tester.pumpAndSettle();

      expect(aiCalls, 1);
      expect(
        tester.getSize(find.byKey(const Key('word_lookup_dict_text'))).height,
        closeTo(dict16Size.height, 0.5),
      );

      // Step to 20, close card, reopen -> hits SQLite ai_cache (aiCalls still 1) and opens at 20;
      // fresh ProviderContainer reading SharedPreferences also restores 20!
      await tester.tap(incFinder);
      await tester.pumpAndSettle();
      await tester.tap(incFinder);
      await tester.pumpAndSettle();
      expect(prefs.getDouble('lingfer.v2.reader_font_size'), 20.0);

      await tester.tap(find.byKey(const Key('word_lookup_close')));
      await tester.pumpAndSettle();
      expect(find.byType(WordLookupSheet), findsNothing);

      // Parallel translation block in background also updated to `s - 1 = 19`!
      final txText = tester.widget<Text>(find.text('在重复双盲试验中，这一差异具有统计显著性。'));
      expect(txText.style?.fontSize, 19.0);

      await tester.tap(find.byKey(const Key('open_lookup_btn')));
      await tester.pumpAndSettle();
      expect(aiCalls, 1);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('word_lookup_context_sense')))
            .style
            ?.fontSize,
        20.0,
      );

      final restartedContainer = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(restartedContainer.dispose);
      expect(
        restartedContainer.read(readingPrefsProvider).readerFontSize,
        20.0,
      );
      semanticsHandle.dispose();
    },
  );

  testWidgets(
    'R1: covers study mode, loading/error/no-dict states, narrow Aa collapse preserving card & text, system TextScaler on Text.rich, and landscape large-font actions',
    (tester) async {
      // 1) Narrow screen (320x640) + long word `counterintuitively` in study mode collapses stepper into `Aa`
      tester.view.physicalSize = const Size(320 * 2, 640 * 2);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      var currentSize = 18.0;
      var savedCount = 0;
      var markedKnownCount = 0;
      var closedCount = 0;

      Widget buildHarness({
        required double fontSize,
        required ReadingMode mode,
        LexiconEntry? entry = _kLongLemmaEntry,
        bool isLoading = false,
        String? aiSense,
        String? aiError,
        double textScale = 1.0,
      }) {
        return MediaQuery(
          data: MediaQueryData(
            size: tester.view.physicalSize / tester.view.devicePixelRatio,
            textScaler: TextScaler.linear(textScale),
          ),
          child: MaterialApp(
            theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.light),
            home: Scaffold(
              body: Stack(
                children: <Widget>[
                  const Text('ORIGINAL_PARAGRAPH_STAYS_VISIBLE'),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: StatefulBuilder(
                      builder: (ctx, setLocal) {
                        currentSize = fontSize;
                        return WordLookupSheet(
                          contextInfo: TappedWordContext(
                            surface: 'counterintuitively',
                            lemma: 'counterintuitively',
                            sentence:
                                'Counterintuitively, larger models generalized better.',
                            paragraphId: 'p-long',
                            entry: entry,
                          ),
                          isAlreadySaved: false,
                          readingMode: mode,
                          typography: ReaderTypographyScale.fromFontSize(
                            currentSize,
                          ),
                          onFontSizeChanged: (next) =>
                              setLocal(() => fontSize = next),
                          onSaveVocab: () => savedCount += 1,
                          onMarkKnown: () => markedKnownCount += 1,
                          onClose: () => closedCount += 1,
                          isAiLoading: isLoading,
                          aiContextSense: aiSense,
                          aiErrorText: aiError,
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }

      // Study mode + AI loading + narrow screen -> shows `Aa` instead of inline `A−/A＋`
      await tester.pumpWidget(
        buildHarness(fontSize: 18, mode: ReadingMode.study, isLoading: true),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('word_lookup_aa_toggle')), findsOneWidget);
      expect(find.byKey(const Key('word_lookup_font_increase')), findsNothing);

      // Tap `Aa` -> opens inline font bar while keeping BOTH word card and original paragraph mounted
      await tester.tap(find.byKey(const Key('word_lookup_aa_toggle')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('word_lookup_inline_font_bar')),
        findsOneWidget,
      );
      expect(find.text('ORIGINAL_PARAGRAPH_STAYS_VISIBLE'), findsOneWidget);

      // Expand study-mode context section -> shows loading placeholder
      await tester.tap(find.text(LingferStrings.senseInContextLabel));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('word_lookup_ai_loading')), findsOneWidget);

      // Tap A＋ inside the expanded inline bar -> updates 18 -> 20 while keeping study context expanded
      await tester.tap(find.byKey(const Key('word_lookup_font_increase')));
      await tester.pumpAndSettle();
      expect(currentSize, 20.0);
      expect(find.byKey(const Key('word_lookup_ai_loading')), findsOneWidget);

      // 2) No dictionary entry + AI failure + 1.35x system TextScaler -> verifies Text.rich single-pass scaling
      await tester.pumpWidget(
        buildHarness(
          fontSize: 18,
          mode: ReadingMode.reading,
          entry: null,
          aiError: LingferStrings.contextSenseUnavailable,
          textScale: 1.0,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(LingferStrings.wordNotInDictionary), findsOneWidget);
      expect(
        find.byKey(const Key('word_lookup_context_fallback')),
        findsOneWidget,
      );
      final sentHeightScale1 = tester
          .getSize(find.byKey(const Key('word_lookup_sentence_text')))
          .height;

      await tester.pumpWidget(
        buildHarness(
          fontSize: 18,
          mode: ReadingMode.reading,
          entry: null,
          aiError: LingferStrings.contextSenseUnavailable,
          textScale: 1.35,
        ),
      );
      await tester.pumpAndSettle();
      final sentRenderScaled = tester.renderObject<RenderParagraph>(
        find.byKey(const Key('word_lookup_sentence_text')),
      );
      expect(sentRenderScaled.textScaler, const TextScaler.linear(1.35));
      // Verify unscaled TextSpan fontSize is still 16 (`18 - 2`), NOT pre-multiplied by 1.35!
      expect(sentRenderScaled.text.style?.fontSize, 16.0);
      final sentHeightScale135 = tester
          .getSize(find.byKey(const Key('word_lookup_sentence_text')))
          .height;
      expect(sentHeightScale135, greaterThan(sentHeightScale1));

      // 3) Landscape (844x390) + largest font (22) -> Save, Mark Known, and Close all reachable without overflow
      tester.view.physicalSize = const Size(844 * 2, 390 * 2);
      tester.view.devicePixelRatio = 2.0;
      await tester.pumpWidget(
        buildHarness(
          fontSize: 22,
          mode: ReadingMode.study,
          entry: _kLongSignificantEntry,
          aiSense: 'adj. 统计显著的',
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const Key('word_lookup_close')));
      expect(closedCount, 1);

      await tester.ensureVisible(find.text(LingferStrings.addToVocab));
      await tester.pumpAndSettle();
      await tester.tap(find.text(LingferStrings.addToVocab));
      await tester.tap(find.text(LingferStrings.markAsKnown));
      expect(savedCount, 1);
      expect(markedKnownCount, 1);
    },
  );

  testWidgets(
    'R1: Settings preview, Original PDF zoom vs lookup font size independence, Reflow switch, and TXT/EPUB re-wrap word hit-testing across iOS & Android',
    (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();

      for (final platform in <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ]) {
        debugDefaultTargetPlatformOverride = platform;
        try {
          await prefs.remove('lingfer.v2.typography_hint_shown');
          await prefs.setDouble('lingfer.v2.reader_font_size', 16.0);

          final zoomBridge = PdfViewZoomBridge(initialScale: 1.0);
          var pdfOriginal = true;
          TappedWordContext? lastTappedWord;

          final lexicon = InMemoryLexiconDataSource(
            entries: const <String, LexiconEntry>{
              'significant': _kLongSignificantEntry,
            },
          );

          await tester.pumpWidget(
            ProviderScope(
              key: ValueKey<TargetPlatform>(platform),
              overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
              child: Consumer(
                builder: (_, ref, _) {
                  final kind = ref.watch(themeKindProvider);
                  return MaterialApp(
                    theme: LingferAppTheme.buildMaterialTheme(kind),
                    home: Scaffold(
                      body: StatefulBuilder(
                        builder: (innerContext, setHostState) {
                          return Consumer(
                            builder: (innerContext, ref, _) {
                              final p = ref.watch(readingPrefsProvider);
                              final glosses = selectGlosses(
                                paragraph: _kAcademicSentence,
                                userLevel: 3,
                                density: GlossDensity.high,
                                glossEnabled: true,
                                knownLemmas: const <String>{},
                                vocabLemmas: const <String>{},
                                lexicon: lexicon,
                              );

                              return ListView(
                                padding: const EdgeInsets.all(16),
                                children: <Widget>[
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: CupertinoButton(
                                      key: const Key('open_pdf_aa'),
                                      onPressed: () =>
                                          LingferBottomSheetShell.show<void>(
                                            context: innerContext,
                                            builder: (_) =>
                                                ReaderTypographySheet(
                                                  isNativePdfView: pdfOriginal,
                                                  pdfZoomBridge: zoomBridge,
                                                  onSwitchToReflow: () =>
                                                      setHostState(
                                                        () =>
                                                            pdfOriginal = false,
                                                      ),
                                                ),
                                          ),
                                      child: const Text('PDF Aa'),
                                    ),
                                  ),
                                  SettingsAppearanceCard(
                                    currentKind: kind,
                                    prefs: p,
                                  ),
                                  const SizedBox(height: 16),
                                  SizedBox(
                                    width: 320,
                                    child: GlossedParagraphText(
                                      key: const Key('rewrap_paragraph'),
                                      paragraphId: 'para-rewrap',
                                      text: _kAcademicSentence,
                                      glosses: glosses,
                                      fontSize: p.readerFontSize,
                                      glossEnabled: true,
                                      lexicon: lexicon,
                                      onWordTap: (w) => lastTappedWord = w,
                                    ),
                                  ),
                                ],
                              );
                            },
                          );
                        },
                      ),
                    ),
                  );
                },
              ),
            ),
          );
          await tester.pumpAndSettle();

          // 1) Settings card uses `阅读字号` + renders live preview at 16
          expect(find.text(LingferStrings.fontSizeLabel), findsOneWidget);
          expect(find.text('正文字号'), findsNothing);
          expect(
            find.byKey(const Key('settings_font_size_preview')),
            findsOneWidget,
          );
          expect(
            tester
                .widget<Text>(find.byKey(const Key('settings_preview_sense')))
                .style
                ?.fontSize,
            16.0,
          );

          final paraHeight16 = tester
              .getSize(find.byKey(const Key('rewrap_paragraph')))
              .height;

          // 2) Open Original PDF Aa panel -> shows `页面缩放`, `切换重排`, and `释义字号`
          pdfOriginal = true;
          await tester.ensureVisible(find.byKey(const Key('open_pdf_aa')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('open_pdf_aa')));
          await tester.pumpAndSettle();

          expect(find.text(LingferStrings.pdfPageZoomLabel), findsOneWidget);
          expect(find.text(LingferStrings.lookupFontSizeLabel), findsOneWidget);
          expect(find.text('100%'), findsOneWidget);

          // Zoom PDF page 100% -> 125% -> 150%: `readerFontSize` remains 16.0!
          await tester.tap(find.byKey(const Key('pdf_aa_zoom_in')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('pdf_aa_zoom_in')));
          await tester.pumpAndSettle();
          expect(zoomBridge.scale, closeTo(1.5, 0.01));
          expect(find.text('150%'), findsOneWidget);
          expect(prefs.getDouble('lingfer.v2.reader_font_size'), 16.0);

          // Change `释义字号` 16 -> 22 inside Original PDF Aa panel: `zoomBridge.scale` remains 1.5!
          await tester.tap(find.text('22').last);
          await tester.pumpAndSettle();
          expect(prefs.getDouble('lingfer.v2.reader_font_size'), 22.0);
          expect(zoomBridge.scale, closeTo(1.5, 0.01));

          // Tap `切换重排` -> closes sheet, flips `pdfOriginal` to false, and reflow paragraph re-wraps to 22!
          await tester.tap(find.byKey(const Key('pdf_aa_switch_reflow')));
          await tester.pumpAndSettle();
          expect(pdfOriginal, isFalse);

          final paraHeight22 = tester
              .getSize(find.byKey(const Key('rewrap_paragraph')))
              .height;
          expect(paraHeight22, greaterThan(paraHeight16));

          // Re-open Aa panel now in Reflow mode -> shows `阅读字号` and one-time gentle hint!
          await tester.tap(find.byKey(const Key('open_pdf_aa')));
          await tester.pumpAndSettle();
          expect(
            find.byKey(const Key('reader_typography_first_hint')),
            findsOneWidget,
          );
          Navigator.of(
            tester.element(find.byType(ReaderTypographySheet)),
          ).pop();
          await tester.pumpAndSettle();

          // Second open in Reflow mode -> one-time hint is no longer shown!
          await tester.tap(find.byKey(const Key('open_pdf_aa')));
          await tester.pumpAndSettle();
          expect(
            find.byKey(const Key('reader_typography_first_hint')),
            findsNothing,
          );
          Navigator.of(
            tester.element(find.byType(ReaderTypographySheet)),
          ).pop();
          await tester.pumpAndSettle();

          // 3) After TXT/EPUB line re-wrap from 16 -> 22, locate `significant`'s new rendered box and tap it!
          await tester.ensureVisible(find.byKey(const Key('rewrap_paragraph')));
          await tester.pumpAndSettle();
          final paraFinder = find.descendant(
            of: find.byKey(const Key('rewrap_paragraph')),
            matching: find.text(_kAcademicSentence),
          );
          final renderPara = tester.renderObject<RenderParagraph>(paraFinder);
          final wordStart = _kAcademicSentence.indexOf('significant');
          final wordBox = renderPara
              .getBoxesForSelection(
                TextSelection(
                  baseOffset: wordStart,
                  extentOffset: wordStart + 'significant'.length,
                ),
              )
              .first
              .toRect();
          final globalWordCenter = renderPara.localToGlobal(wordBox.center);
          lastTappedWord = null;
          await tester.tapAt(globalWordCenter);
          await tester.pumpAndSettle();

          expect(lastTappedWord, isNotNull);
          expect(lastTappedWord!.lemma, 'significant');

          zoomBridge.dispose();
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      }
    },
  );
}
