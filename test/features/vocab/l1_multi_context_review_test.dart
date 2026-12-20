import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/core/db/tables.dart';
import 'package:lingfer/core/db/vocab_dao.dart';
import 'package:lingfer/core/storage/book_storage_paths.dart';
import 'package:lingfer/features/lexicon/data/lexicon_repository.dart';
import 'package:lingfer/features/lexicon/domain/lexicon_models.dart';
import 'package:lingfer/features/library/ui/library_pickers.dart';
import 'package:lingfer/features/reader/ui/connected_word_lookup_sheet.dart';
import 'package:lingfer/features/vocab/data/vocab_service.dart';
import 'package:lingfer/features/vocab/domain/vocab_source_resolver.dart';
import 'package:lingfer/features/vocab/ui/review_screen.dart';
import 'package:lingfer/shared/widgets/widgets.dart';
import 'package:path/path.dart' as p;

import 'l1_multi_context_domain_test.dart';

class _FakeFilePicker implements LibraryFilePicker {
  _FakeFilePicker(this.nextPath);
  String? nextPath;
  @override
  Future<String?> pickVerifiedBookFile() async => nextPath;
}

void main() {
  testWidgets(
    'L1 end-to-end: multi-context significant save, closeOnSave, cloze review, source filter, missing-book recovery & reliable relink',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final dir = Directory.systemTemp.createTempSync('lingfer_l1_e2e_');
      BookStoragePaths.setBooksRootPath(dir.path);
      addTearDown(() {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });

      final lexicon = buildL1TestLexicon();
      final offlineAi =
          AiClient(vocabDao: db.vocabDao, proxyUrl: '', appSecret: '');
      final svc = VocabService(vocabDao: db.vocabDao, aiClient: offlineAi);
      final now = DateTime(2026, 12, 18, 9);

      for (final spec in <(String, String, String, String, String)>[
        (
          'paper-a',
          'Clinical Trial Paper',
          'ch-a',
          'pa-1',
          'The difference was statistically significant.',
        ),
        (
          'paper-b',
          'Faculty Tribute Essay',
          'ch-b',
          'pb-1',
          'She made a significant contribution.',
        ),
      ]) {
        await db.booksDao.insertBookWithContent(
          book: BooksCompanion.insert(
            id: spec.$1,
            title: spec.$2,
            author: 'Author',
            sourceType: 'txt',
            filePath: p.join(dir.path, '${spec.$1}.txt'),
            addedAt: now,
          ),
          chapterEntries: <ChaptersCompanion>[
            ChaptersCompanion.insert(
              id: spec.$3,
              bookId: spec.$1,
              index: 0,
              title: 'Body',
            ),
          ],
          paragraphEntries: <ParagraphsCompanion>[
            ParagraphsCompanion.insert(
              id: spec.$4,
              bookId: spec.$1,
              chapterId: spec.$3,
              index: 0,
              content: spec.$5,
            ),
          ],
        );
      }

      final fakePicker = _FakeFilePicker(null);
      final lightTheme =
          LingferAppTheme.buildMaterialTheme(LingferThemeKind.light);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            aiClientProvider.overrideWithValue(offlineAi),
            lexiconDataSourceProvider.overrideWith((_) async => lexicon),
            libraryFilePickerProvider.overrideWithValue(fakePicker),
          ],
          child: MaterialApp(
            theme: lightTheme,
            home: Scaffold(
              body: Builder(
                builder: (ctx) => Center(
                  child: ElevatedButton(
                    key: const Key('open_lookup_1'),
                    onPressed: () => LingferBottomSheetShell.show<void>(
                      context: ctx,
                      builder: (_) => ConnectedWordLookupSheet(
                        bookId: 'paper-a',
                        contextInfo: TappedWordContext(
                          surface: 'significant',
                          lemma: 'significant',
                          sentence:
                              'The difference was statistically significant.',
                          paragraphId: 'pa-1',
                          entry: lexicon.lookup('significant'),
                        ),
                        initiallySaved: false,
                        initialSaveState: LookupVocabSaveState.notSaved,
                        closeOnSave: true,
                        onMarkedKnown: () {},
                      ),
                    ),
                    child: const Text('Lookup 1'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_lookup_1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(LingferStrings.addToVocab));
      await tester.pumpAndSettle();
      expect(find.byType(ConnectedWordLookupSheet), findsNothing);

      final savedItem = (await db.vocabDao.getAllVocabWithSource()).single;
      await db.vocabDao.updateSingleContextSense(
        vocabId: savedItem.entry.id,
        contextId: savedItem.primaryContext!.id,
        contextSense: '统计显著',
        senseSource: VocabSenseSource.ai,
      );
      expect(
        await svc.saveWordToVocabChecked(
          lemma: 'significant',
          surface: 'significant',
          sentence: 'The difference was statistically significant.',
          bookId: 'paper-a',
          paragraphId: 'pa-1',
          dictSense: 'adj. 显著的；重要的',
          allowAdditionalContext: true,
          now: now,
        ),
        VocabSaveOutcome.duplicate,
      );
      expect(
        await svc.saveWordToVocabChecked(
          lemma: 'significant',
          surface: 'significant',
          sentence: 'She made a significant contribution.',
          bookId: 'paper-b',
          paragraphId: 'pb-1',
          dictSense: 'adj. 显著的；重要的',
          contextSense: '重要的',
          senseSource: VocabSenseSource.ai,
          allowAdditionalContext: true,
          now: now.add(const Duration(minutes: 5)),
        ),
        VocabSaveOutcome.contextAdded,
      );

      final paperBReviews = await db.vocabDao.getReviewsBySource(
        sourceKey: 'paper-b',
        asOf: now,
      );
      expect(
        paperBReviews.single.contextForSource('paper-b')!.contextSense,
        '重要的',
      );

      // Promote Paper B then switch primary back to Paper A to verify primary toggle
      final twoCtx = (await db.vocabDao.getAllVocabWithSource()).single;
      final ctxB =
          twoCtx.contexts.firstWhere((c) => c.bookId == 'paper-b');
      final ctxA =
          twoCtx.contexts.firstWhere((c) => c.bookId == 'paper-a');
      await svc.setPrimaryContext(
        vocabId: twoCtx.entry.id,
        contextId: ctxB.id,
      );
      expect(
        (await db.vocabDao.getAllVocabWithSource())
            .single
            .primaryContext!
            .contextSense,
        '重要的',
      );
      await svc.setPrimaryContext(
        vocabId: twoCtx.entry.id,
        contextId: ctxA.id,
      );

      await db.booksDao.deleteBookCascade('paper-a');
      expect(
        (await db.vocabDao.getAllVocabWithSource()).single.displaySourceTitle,
        'Clinical Trial Paper',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            aiClientProvider.overrideWithValue(offlineAi),
            lexiconDataSourceProvider.overrideWith((_) async => lexicon),
            libraryFilePickerProvider.overrideWithValue(fakePicker),
          ],
          child: MaterialApp(theme: lightTheme, home: const ReviewScreen()),
        ),
      );
      await tester.pumpAndSettle();

      final promptRich = tester.widget<RichText>(
        find.byKey(const Key('review_prompt_sentence_richtext')),
      );
      expect(
        promptRich.text.toPlainText(),
        'The difference was statistically ______.',
      );
      expect(find.byKey(const Key('review_revealed_source_jump')), findsNothing);

      await tester.tap(find.text('统计显著'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('review_revealed_surface_word')),
        findsOneWidget,
      );
      expect(
        find.textContaining('She made a significant contribution.'),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('review_revealed_source_jump')),
        findsOneWidget,
      );

      // Viewing the revealed answer + tapping source jump does NOT write SM-2 yet
      expect(
        (await db.vocabDao.getAllVocabWithSource()).single.reviewState!.repetitions,
        0,
      );

      await tester.tap(find.byKey(const Key('review_revealed_source_jump')));
      await tester.pumpAndSettle();
      expect(find.text(LingferStrings.missingSourceSheetTitle), findsOneWidget);
      expect(find.text(LingferStrings.relinkLocalSourceFile), findsOneWidget);

      // Dismiss recovery sheet ('继续复习') and tap '下一词' -> writes SM-2 once (reps = 1)
      await tester.tap(find.byKey(const Key('missing_source_continue_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(LingferStrings.reviewNextItem));
      await tester.pumpAndSettle();

      final afterFirstGrade = (await db.vocabDao.getAllVocabWithSource()).single;
      expect(afterFirstGrade.reviewState!.repetitions, 1);
      // Re-practicing same logical day in '按来源' does NOT double-advance SM-2
      expect(
        (await svc.submitReviewGrade(
          item: afterFirstGrade,
          grade: 4,
          now: DateTime.now(),
        ))
            .repetitions,
        1,
      );

      final (wrongRelink, rightRelink) = await tester.runAsync(() async {
        await db.booksDao.insertBookWithContent(
          book: BooksCompanion.insert(
            id: 'wrong-book',
            title: 'Cooking Recipe',
            author: 'Chef',
            sourceType: 'txt',
            filePath: p.join(dir.path, 'wrong.txt'),
            addedAt: now,
          ),
          chapterEntries: <ChaptersCompanion>[
            ChaptersCompanion.insert(
              id: 'ch-w',
              bookId: 'wrong-book',
              index: 0,
              title: 'Body',
            ),
          ],
          paragraphEntries: <ParagraphsCompanion>[
            ParagraphsCompanion.insert(
              id: 'pw-1',
              bookId: 'wrong-book',
              chapterId: 'ch-w',
              index: 0,
              content: 'Completely unrelated cooking recipe about apples.',
            ),
          ],
        );
        await db.booksDao.insertBookWithContent(
          book: BooksCompanion.insert(
            id: 'restored-paper-a',
            title: 'Clinical Trial Paper',
            author: 'Author',
            sourceType: 'txt',
            filePath: p.join(dir.path, 'restored_trial.txt'),
            addedAt: now,
          ),
          chapterEntries: <ChaptersCompanion>[
            ChaptersCompanion.insert(
              id: 'ch-r',
              bookId: 'restored-paper-a',
              index: 0,
              title: 'Results',
            ),
          ],
          paragraphEntries: <ParagraphsCompanion>[
            ParagraphsCompanion.insert(
              id: 'pr-1',
              bookId: 'restored-paper-a',
              chapterId: 'ch-r',
              index: 0,
              content:
                  'The difference was statistically significant. Follow-up confirmed stability.',
            ),
          ],
        );
        final w = await VocabSourceResolver.tryRelinkToBook(
          booksDao: db.booksDao,
          readerDao: db.readerDao,
          vocabDao: db.vocabDao,
          vocabId: afterFirstGrade.entry.id,
          contextId: afterFirstGrade.primaryContext!.id,
          candidateBookId: 'wrong-book',
          sentence: 'The difference was statistically significant.',
          surface: 'significant',
          lemma: 'significant',
        );
        final r = await VocabSourceResolver.tryRelinkToBook(
          booksDao: db.booksDao,
          readerDao: db.readerDao,
          vocabDao: db.vocabDao,
          vocabId: afterFirstGrade.entry.id,
          contextId: afterFirstGrade.primaryContext!.id,
          candidateBookId: 'restored-paper-a',
          sentence: 'The difference was statistically significant.',
          surface: 'significant',
          lemma: 'significant',
        );
        return (w, r);
      }) as (SourceJumpResolution, SourceJumpResolution);

      expect(wrongRelink.canJump, isFalse);
      expect(rightRelink.canJump, isTrue);
      expect(rightRelink.bookId, 'restored-paper-a');
      expect(rightRelink.paragraphId, 'pr-1');
      expect(rightRelink.highlightWord, 'significant');
    },
  );
}
