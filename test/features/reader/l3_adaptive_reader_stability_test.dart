import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/vocab_dao.dart';
import 'package:lingfer/features/lexicon/data/lexicon_repository.dart';
import 'package:lingfer/features/lexicon/domain/lexicon_models.dart';
import 'package:lingfer/features/reader/domain/reader_session_controller.dart';
import 'package:lingfer/features/reader/domain/reading_mode.dart';
import 'package:lingfer/features/reader/ui/gloss_paragraph_layout.dart';
import 'package:lingfer/features/reader/ui/word_lookup_sheet.dart';
import 'package:lingfer/features/vocab/data/vocab_service.dart';

void main() {
  test(
    'L3 anti-line-jump stability: Day-2 lookup on visible Paragraph 1 keeps Paragraph 1 height stable (0.0px jump), promotes on Paragraph 2, and updates Paragraph 1 on explicit setting change',
    () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      final nowAnchor = DateTime.now();
      final day1 = nowAnchor.subtract(const Duration(days: 2));
      final day2 = nowAnchor.subtract(const Duration(days: 1));
      const p1Text =
          'The significant observation appeared in the initial experiment.';
      const p2Text =
          'Another significant correlation emerged in the second section.';

      await db.booksDao.insertBookWithContent(
        book: BooksCompanion.insert(
          id: 'b-stable',
          title: 'Stability Study',
          author: 'Author',
          sourceType: 'txt',
          filePath: '/tmp/stable.txt',
          addedAt: day1,
        ),
        chapterEntries: <ChaptersCompanion>[
          ChaptersCompanion.insert(
            id: 'ch-1',
            bookId: 'b-stable',
            index: 0,
            title: 'Chapter 1',
          ),
        ],
        paragraphEntries: <ParagraphsCompanion>[
          ParagraphsCompanion.insert(
            id: 'p-1',
            bookId: 'b-stable',
            chapterId: 'ch-1',
            index: 0,
            content: p1Text,
          ),
          ParagraphsCompanion.insert(
            id: 'p-2',
            bookId: 'b-stable',
            chapterId: 'ch-1',
            index: 1,
            content: p2Text,
          ),
        ],
      );

      final lexicon = InMemoryLexiconDataSource(
        stopwords: const <String>{'the', 'in'},
        entries: const <String, LexiconEntry>{
          'significant': LexiconEntry(
            word: 'significant',
            phonetic: 'sɪɡˈnɪfɪkənt',
            level: 3, // Within CET-6 (userLevel 4) -> unglossed unless promoted!
            frq: 1200,
            shortZh: '显著的',
            fullZh: 'adj. 显著的；重大的',
          ),
          'observation': LexiconEntry(
            word: 'observation',
            phonetic: '',
            level: 3,
            frq: 1800,
            shortZh: '观察',
            fullZh: 'n. 观察',
          ),
          'correlation': LexiconEntry(
            word: 'correlation',
            phonetic: '',
            level: 4,
            frq: 3500,
            shortZh: '相关性',
            fullZh: 'n. 相关性',
          ),
        },
      );

      final svc = VocabService(
        vocabDao: db.vocabDao,
        aiClient: AiClient(vocabDao: db.vocabDao, proxyUrl: '', appSecret: ''),
      );

      // Day 1 active lookup (1 study day -> below 2-day promotion threshold)
      await svc.recordActiveWordLookup(
        lemma: 'significant',
        surface: 'significant',
        bookId: 'b-stable',
        now: day1,
      );

      final helper = ReaderSessionHelper(
        booksDao: db.booksDao,
        readerDao: db.readerDao,
        vocabDao: db.vocabDao,
      );
      addTearDown(helper.dispose);

      final window = (await helper.loadBookWindow(bookId: 'b-stable'))!;
      final p1 = window.windowParagraphs[0];
      final p2 = window.windowParagraphs[1];

      // Mark Paragraph 1 as currently visible on screen (`p-2` is offscreen ahead)
      helper.updateVisibleParagraphIds(const <String>{'p-1'});

      final p1Before = helper.glossesForParagraph(
        paragraph: p1,
        userLevel: 4,
        density: GlossDensity.medium,
        glossEnabled: true,
        adaptiveEnabled: true,
        knownLemmas: const <String>{},
        vocabLemmas: const <String>{},
        lexicon: lexicon,
      );
      expect(
        p1Before,
        isEmpty,
        reason: '1-day lookup within userLevel=4 has 0 regular glosses',
      );

      double measureTotalHeight(String text, List<WordGloss> glosses) {
        final hasRegular = glosses.any((g) => g.kind == GlossKind.regular);
        final plan = computeGlossParagraphLayout(
          text: text,
          effectiveBodyStyle: TextStyle(
            fontSize: 18,
            height: hasRegular
                ? LingferTokens.readerLineHeightGlossed
                : LingferTokens.readerLineHeightPlain,
          ),
          glossStyle: const TextStyle(fontSize: 11, height: 1.05),
          textScaler: TextScaler.noScaling,
          locale: const Locale('en'),
          heightBehavior: kUnifiedParagraphHeightBehavior,
          maxWidth: 340,
          glosses: glosses,
          showInlineZh: true,
        );
        return plan.firstLineTopPad + plan.bodyHeight;
      }

      final p1HeightBefore = measureTotalHeight(p1.content, p1Before);

      // Simulate Day-2 active lookup on currently visible Paragraph 1:
      // Reader locks Paragraph 1 BEFORE recording lookup and refreshing window signals (`forceUpdateVisible: false`).
      helper.lockParagraphForLookup(p1.id);
      await db.vocabDao.upsertActiveLookupProfile(
        lemma: 'significant',
        surface: 'significant',
        bookId: 'b-stable',
        now: day2,
      );
      // Refresh window signals as of day2 (passive refresh, forceUpdateVisible: false)
      await helper.refreshWindowAdaptiveSignals(forceUpdateVisible: false);

      // Re-evaluate Paragraph 1 (still visible!) and Paragraph 2 (next paragraph)
      final p1AfterPassiveLookup = helper.glossesForParagraph(
        paragraph: p1,
        userLevel: 4,
        density: GlossDensity.medium,
        glossEnabled: true,
        adaptiveEnabled: true,
        knownLemmas: const <String>{},
        vocabLemmas: const <String>{},
        lexicon: lexicon,
      );
      final p1HeightAfter =
          measureTotalHeight(p1.content, p1AfterPassiveLookup);
      expect(
        p1AfterPassiveLookup,
        isEmpty,
        reason: 'Current visible paragraph stays locked without jumping lines',
      );
      expect(p1HeightAfter - p1HeightBefore, 0.0);

      final p2NextParagraph = helper.glossesForParagraph(
        paragraph: p2,
        userLevel: 4,
        density: GlossDensity.medium,
        glossEnabled: true,
        adaptiveEnabled: true,
        knownLemmas: const <String>{},
        vocabLemmas: const <String>{},
        lexicon: lexicon,
      );
      expect(
        p2NextParagraph.map((g) => g.lemma),
        contains('significant'),
        reason: 'Next paragraph immediately receives promoted personal gloss',
      );

      // Explicit setting change (`density: medium -> high`) immediately updates Paragraph 1 too!
      final p1AfterExplicitSetting = helper.glossesForParagraph(
        paragraph: p1,
        userLevel: 4,
        density: GlossDensity.high,
        glossEnabled: true,
        adaptiveEnabled: true,
        knownLemmas: const <String>{},
        vocabLemmas: const <String>{},
        lexicon: lexicon,
      );
      expect(
        p1AfterExplicitSetting.map((g) => g.lemma),
        contains('significant'),
        reason: 'Explicit setting change updates visible paragraph immediately',
      );
    },
  );

  testWidgets(
    'L3 WordLookupSheet on mastered word in new polysemous context shows「＋ 再存这个例句」and「重新学习」with plain-Chinese explanation',
    (tester) async {
      var savedNewUsage = 0;
      var triggeredRelearn = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.light),
          home: Scaffold(
            body: WordLookupSheet(
              contextInfo: const TappedWordContext(
                surface: 'significant',
                lemma: 'significant',
                sentence: 'She made a significant contribution to the project.',
                paragraphId: 'p-2',
                entry: LexiconEntry(
                  word: 'significant',
                  phonetic: 'sɪɡˈnɪfɪkənt',
                  level: 3,
                  frq: 1200,
                  shortZh: '显著的',
                  fullZh: 'adj. 显著的；重要的；有意义的',
                ),
              ),
              isAlreadySaved: false,
              isKnownWord: true,
              isMasteredVocab: true,
              canAddAdditionalContext: true,
              readingMode: ReadingMode.study,
              aiContextSense: 'adj. 重大的；重要的',
              firstEncounterBookTitle: 'Statistical Methods',
              firstEncounterSentence:
                  'The difference was statistically significant.',
              archiveReasonText:
                  '背单词进度已达标，正文不再自动标提示；遇到新意思可单独存例句，忘了也能点「重新学习」。',
              onSaveVocab: () => savedNewUsage++,
              onMarkKnown: () {},
              onUndoKnown: () => triggeredRelearn++,
            ),
          ),
        ),
      );

      expect(find.text(LingferStrings.saveAdditionalContext), findsOneWidget);
      expect(find.text(LingferStrings.relearnAction), findsOneWidget);
      expect(find.byKey(const Key('word_lookup_archive_reason')), findsOneWidget);
      expect(tester.takeException(), isNull);

      final saveFinder = find.text(LingferStrings.saveAdditionalContext);
      await tester.ensureVisible(saveFinder);
      await tester.pumpAndSettle();
      await tester.tap(saveFinder);
      await tester.pump();
      expect(savedNewUsage, 1);

      final relearnFinder = find.text(LingferStrings.relearnAction);
      await tester.ensureVisible(relearnFinder);
      await tester.pumpAndSettle();
      await tester.tap(relearnFinder);
      await tester.pump();
      expect(triggeredRelearn, 1);
    },
  );
}
