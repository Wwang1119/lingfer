import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/core/db/vocab_dao.dart';
import 'package:lingfer/features/lexicon/data/lexicon_repository.dart';
import 'package:lingfer/features/vocab/data/vocab_service.dart';
import 'package:lingfer/features/vocab/domain/vocab_profile_explainer.dart';
import 'package:lingfer/features/vocab/ui/review_screen.dart';

void main() {
  late AppDatabase db;
  late VocabService service;
  late AiClient offline;
  final date = DateTime(2026, 1, 8, 9);

  setUp(() async {
    db = AppDatabase.inMemory();
    offline = AiClient(vocabDao: db.vocabDao, proxyUrl: '', appSecret: '');
    service = VocabService(vocabDao: db.vocabDao, aiClient: offline);
    await service.saveWordToVocab(
      lemma: 'lingfer',
      surface: 'Lingfer',
      sentence: '',
      bookId: '',
      paragraphId: '',
      dictSense: '',
      now: date,
    );
  });
  tearDown(() => db.close());

  Future<void> failWrites() => db.customStatement("""
    CREATE TRIGGER fail_review BEFORE UPDATE ON vocab_profiles BEGIN
    SELECT RAISE(ABORT, 'simulated storage failure'); END
  """);

  test(
    'a failed grade rolls back the interval and leaves the same answer retryable',
    () async {
      final item = (await db.vocabDao.getVocabWithSourceByLemma('lingfer'))!;
      await failWrites();
      await expectLater(
        service.submitReviewGrade(item: item, grade: 1, now: date),
        throwsA(anything),
      );
      final after = (await db.vocabDao.getVocabWithSourceByLemma('lingfer'))!;
      expect(after.reviewState, item.reviewState);
      expect(after.profile, item.profile);
      await db.customStatement('DROP TRIGGER fail_review');
      await service.submitReviewGrade(item: item, grade: 1, now: date);
      await expectLater(
        service.submitReviewGrade(item: item, grade: 1, now: date),
        throwsA(isA<ReviewSnapshotChanged>()),
      );
      expect(
        (await db.vocabDao.getVocabWithSourceByLemma(
          'lingfer',
        ))!.profile!.recentFirstAttemptLapses,
        1,
      );
    },
  );

  test(
    'early practice, stale cards and deleted words cannot advance or recreate a schedule',
    () async {
      Future<void> answer(DateTime day) async {
        final item = (await db.vocabDao.getVocabWithSourceByLemma('lingfer'))!;
        await service.submitReviewGrade(item: item, grade: 4, now: day);
      }

      await answer(date);
      await answer(date.add(const Duration(days: 1)));
      final second = (await db.vocabDao.getVocabWithSourceByLemma('lingfer'))!;
      await answer(date.add(const Duration(days: 2)));
      final early = (await db.vocabDao.getVocabWithSourceByLemma('lingfer'))!;
      expect(second.reviewState!.repetitions, 2);
      expect(early.reviewState, second.reviewState);
      await service.deleteVocab(early.entry.id);
      await expectLater(
        service.submitReviewGrade(item: early, grade: 4, now: date),
        throwsA(isA<ReviewSnapshotChanged>()),
      );
      expect(await db.select(db.reviewStates).get(), isEmpty);
    },
  );

  test(
    'invalid and repeated lookup days never count toward adaptive prompts',
    () {
      expect(
        parseLookupStudyDays(
          '2026-02-29,2026-13-01,2026-01-01,2026-01-01,2026-3-6,garbage',
        ),
        ['2026-01-01'],
      );
    },
  );

  test(
    'concurrent saves deduplicate one usage but keep the same sentence from another book',
    () async {
      Future<bool> add(String title) => service.saveWordToVocab(
        lemma: 'bank',
        surface: 'bank',
        sentence: 'We sat on the bank.',
        bookId: title,
        paragraphId: 'p1',
        dictSense: '岸',
        allowAdditionalContext: true,
        now: date,
      );
      final results = await Future.wait([add('book-a'), add('book-a')]);
      expect(results.where((ok) => ok), hasLength(1));
      expect(await add('book-b'), isTrue);
      final current = (await db.vocabDao.getVocabWithSourceByLemma('bank'))!;
      expect(current.contexts, hasLength(2));
      for (final id in ['book-a', 'book-b']) {
        final source = await db.vocabDao.getReviewsBySource(
          sourceKey: id,
          asOf: date,
        );
        expect(source.single.entry.id, current.entry.id);
      }
    },
  );

  test(
    'a collision while splitting leaves the full original and no partial cards',
    () async {
      final original = (await db.vocabDao.getVocabWithSourceByLemma(
        'lingfer',
      ))!;
      await service.saveWordToVocab(
        lemma: 'fer',
        surface: 'fer',
        sentence: '',
        bookId: '',
        paragraphId: '',
        dictSense: '铁',
      );
      await expectLater(
        service.splitVocabEntry(
          oldEntry: original.entry,
          spaceSeparatedWords: 'ling fer',
          lexicon: InMemoryLexiconDataSource(),
        ),
        throwsA(isA<VocabEditConflict>()),
      );
      expect(await db.vocabDao.getVocabByLemma('ling'), isNull);
      expect(await db.vocabDao.getVocabByLemma('lingfer'), original.entry);
      await expectLater(
        service.replaceVocabWord(
          oldEntry: original.entry,
          correctedWord: 'fer',
          lexicon: InMemoryLexiconDataSource(),
        ),
        throwsA(isA<VocabEditConflict>()),
      );
      expect((await db.select(db.vocabEntries).get()), hasLength(2));
    },
  );

  test(
    'a spelling correction keeps the local card, review, alternate sources and current definition',
    () async {
      for (final id in ['alpha', 'beta']) {
        await service.saveWordToVocab(
          lemma: 'wordd',
          surface: 'wordd',
          sentence: 'A wordd in this book.',
          bookId: id,
          paragraphId: 'p1',
          dictSense: '单词',
          contextSense: id == 'alpha' ? '用户订正' : null,
          senseSource: id == 'alpha' ? 'user' : null,
          allowAdditionalContext: true,
          now: date,
        );
      }
      final original = (await db.vocabDao.getVocabWithSourceByLemma('wordd'))!;
      await service.submitReviewGrade(item: original, grade: 4, now: date);
      final graded = (await db.vocabDao.getVocabWithSourceByLemma('wordd'))!;
      expect(
        await service.replaceVocabWord(
          oldEntry: graded.entry,
          correctedWord: 'word',
          lexicon: InMemoryLexiconDataSource(),
        ),
        isTrue,
      );
      final updated = (await db.vocabDao.getVocabWithSourceByLemma('word'))!;
      expect(updated.entry.id, original.entry.id);
      expect(updated.reviewState, graded.reviewState);
      expect(updated.contexts, hasLength(2));
      expect(updated.entry.contextSense, '用户订正');
      expect(updated.profile?.lemma, 'word');
      await service.setPrimaryContext(
        vocabId: updated.entry.id,
        contextId: updated.contexts.last.id,
      );
      expect(
        (await db.vocabDao.getVocabByLemma('word'))!.contextSense,
        isEmpty,
      );
    },
  );

  testWidgets(
    'large type, short landscape, no invented answer and a failed write stays on the card',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(568, 320);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            aiClientProvider.overrideWithValue(offline),
            lexiconDataSourceProvider.overrideWith(
              (_) async => InMemoryLexiconDataSource(),
            ),
          ],
          child: MaterialApp(
            theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.dark),
            home: const MediaQuery(
              data: MediaQueryData(
                size: Size(568, 320),
                textScaler: TextScaler.linear(1.6),
              ),
              child: ReviewScreen(
                sourceFilterTitle: '这是一个非常非常长的复习来源标题，不应该导致窄屏溢出',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('核心词义'), findsNothing);
      Future<void> press(String label) async {
        final target = find.text(label);
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await press('查看词形并自评');
      await failWrites();
      await press('记得');
      expect(find.textContaining('本题还没有保存'), findsOneWidget);
      expect(find.text('记得'), findsOneWidget);
      await db.customStatement('DROP TRIGGER fail_review');
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      await press('记得');
      expect(find.text(LingferStrings.reviewCompleteTitle), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
