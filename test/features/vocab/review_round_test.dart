import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/tables.dart';
import 'package:lingfer/core/db/vocab_dao.dart';
import 'package:lingfer/features/lexicon/data/lexicon_repository.dart';
import 'package:lingfer/features/vocab/data/review_round.dart';
import 'package:lingfer/features/vocab/data/vocab_service.dart';
import 'package:lingfer/features/vocab/domain/review_quiz_engine.dart';
import 'package:lingfer/features/vocab/domain/review_timing.dart';
import '../learning_sync/learning_journal_test.dart'
    show vocabulary, date, addEdition;

void main() {
  late AppDatabase db;
  late VocabService service;
  final lexicon = InMemoryLexiconDataSource();
  Future<void> add({
    String word = 'bank',
    String book = 'river',
    String? sense = '河岸',
    String text = 'The river bank is green.',
  }) async {
    expect(
      await service.saveWordToVocab(
        lemma: word,
        surface: word,
        sentence: text,
        bookId: book,
        paragraphId: '$book-p',
        dictSense: 'n. 银行；河岸',
        contextSense: sense,
        allowAdditionalContext: true,
        now: date,
      ),
      isTrue,
    );
  }

  Future<ReviewRound> start([String? source]) =>
      ReviewRound.load(service, source: source, now: date);
  Future<VocabWithSource> bank() async =>
      (await db.vocabDao.getVocabWithSourceByLemma('bank'))!;

  setUp(() {
    db = AppDatabase.inMemory();
    service = vocabulary(db);
  });
  tearDown(() => db.close());

  test(
    'sense and options always belong to the requested example, even with an empty gloss',
    () async {
      await add();
      await add(book: 'town', sense: null, text: 'She works at a bank.');
      final home = await start('river');
      expect(
        home.current.choices(lexicon, 5).singleWhere((c) => c.isCorrect).text,
        '河岸',
      );
      final town = await start(' town ');
      expect(town.current.sentence, 'She works at a bank.');
      expect(town.current.sense, isEmpty);
      expect(town.current.needsContext, isTrue);
      expect(town.current.choices(lexicon, 3), isEmpty);
      expect(town.current.otherExamples.single.contextSense, '河岸');
      await db.vocabDao.updateSingleContextSense(
        vocabId: town.current.entry.id,
        contextId: town.current.example!.id,
        contextSense: '银行',
        senseSource: VocabSenseSource.user,
      );
      expect(
        await town.answer(correct: true, now: date),
        ReviewResult.refreshed,
      );
      expect(
        town.current.choices(lexicon, 3).singleWhere((c) => c.isCorrect).text,
        '银行',
      );
      expect((await bank()).reviewState!.lastReviewedAt, isNull);
      expect(town.completedUniqueCount, 0);
      expect(
        await town.answer(correct: true, now: date),
        ReviewResult.answered,
      );
      expect(town.firstAttemptRememberedCount, 1);
    },
  );

  test(
    'cloze questions do not clip or discard a qualification to make an answer fit',
    () async {
      expect(normalizeChoiceSense('adj. 统计学上显著的'), isEmpty);
      expect(normalizeChoiceSense('n. 一段很长的解释；河岸（名词）'), '河岸');
      await add(sense: '河岸，不指金融机构');
      final round = await start();
      expect(round.current.choices(lexicon, 71), isEmpty);
      expect(round.current.sense, '河岸，不指金融机构');
    },
  );

  test('a deleted re-test cannot create a stand-alone known word', () async {
    await add();
    final round = await start();
    await round.answer(correct: false, now: date);
    expect(round.isCurrentRequeued, isTrue);
    await service.deleteSavedCard(await bank());
    expect(
      await round.answer(correct: true, mastered: true, now: date),
      ReviewResult.removed,
    );
    expect(round.isFinished, isTrue);
    expect(round.completedUniqueCount, 1);
    expect(round.firstAttemptRememberedCount, 0);
    expect(await db.vocabDao.getKnownLemmas(), isEmpty);
    expect(await db.vocabDao.getAllVocabWithSource(), isEmpty);
  });

  test(
    'a review on another device during the retry takes precedence over stale mastery',
    () async {
      await add();
      final round = await start();
      await round.answer(correct: false, now: date);
      final day2 = date.add(const Duration(days: 1));
      await service.submitReviewGrade(item: await bank(), grade: 4, now: day2);
      final fresh = await bank();
      expect(
        await round.answer(correct: true, mastered: true, now: day2),
        ReviewResult.removed,
      );
      expect((await bank()).reviewState, fresh.reviewState);
      expect(await db.vocabDao.getKnownLemmas(), isEmpty);
    },
  );

  test(
    'concurrent taps and a failed transaction never advance the queue twice',
    () async {
      await add();
      final round = await start();
      final outcomes = await Future.wait([
        round.answer(correct: false, now: date),
        round.answer(correct: true, now: date),
      ]);
      expect(outcomes, [ReviewResult.answered, ReviewResult.busy]);
      final missed = await bank();
      expect(missed.profile!.recentFirstAttemptLapses, 1);
      await db.customStatement(
        """CREATE TRIGGER fail_know BEFORE INSERT ON known_words
      BEGIN SELECT RAISE(ABORT, 'full'); END""",
      );
      await expectLater(
        round.answer(correct: true, mastered: true, now: date),
        throwsA(anything),
      );
      expect(round.isCurrentRequeued, isTrue);
      expect((await bank()).isMastered, isFalse);
      expect((await bank()).reviewState, missed.reviewState);
      await db.customStatement('DROP TRIGGER fail_know');
      expect(
        await round.answer(correct: true, mastered: true, now: date),
        ReviewResult.answered,
      );
      expect(round.isFinished, isTrue);
      expect(round.firstAttemptRememberedCount, 0);
      expect((await bank()).isMastered, isTrue);
      expect(await db.vocabDao.getKnownLemmas(), contains('bank'));
    },
  );

  test(
    'deleting a different unscored card preserves progress on the remaining batch',
    () async {
      await add();
      await add(word: 'green', sense: '绿色');
      await add(word: 'river', sense: '河流');
      final round = await start();
      expect(round.pendingCount, 3);
      await round.answer(correct: true, now: date);
      await service.deleteSavedCard(round.current.item);
      expect(await round.refresh(), ReviewResult.removed);
      expect(round.totalUnique, 2);
      expect(round.pendingCount, 1);
      expect(round.completedUniqueCount, 1);
      expect(round.firstAttemptRememberedCount, 1);
      await round.answer(correct: true, now: date);
      expect(round.firstAttemptRememberedCount, 2);
      expect(round.isFinished, isTrue);
    },
  );

  test(
    'only relinking a source retains the selected answer and follows its example ID',
    () async {
      await add();
      await add(book: 'town', sense: '银行', text: 'She works at a bank.');
      final round = await start('town');
      final q = round.current;
      await addEdition(db, 'new', text: q.sentence);
      expect(
        await db.vocabDao.relinkVocabContextSource(
          vocabId: q.entry.id,
          contextId: q.example!.id,
          bookId: 'new',
          bookTitleSnapshot: 'New book',
          paragraphId: 'new-p',
          expected: q.item,
        ),
        isTrue,
      );
      expect(await round.refresh(), ReviewResult.unchanged);
      expect(round.current.example!.bookId, 'new');
      expect(round.current.sense, '银行');
      expect(round.current.available, isTrue);
      expect((await bank()).reviewState!.lastReviewedAt, isNull);
      expect(
        await round.answer(correct: true, now: date),
        ReviewResult.answered,
      );
      expect((await bank()).reviewState!.repetitions, 1);
    },
  );

  test(
    'preview and grade agree through early practice and graduation',
    () async {
      await add();
      var now = date;
      for (int i = 0; i < 4; i++) {
        final current = await bank();
        final timing = ReviewTiming.compute(
          current.reviewState,
          grade: 4,
          now: now,
        );
        expect(timing.isEarly, isFalse);
        await service.submitReviewGrade(item: current, grade: 4, now: now);
        final updated = await bank();
        expect(updated.reviewState!.dueAt, timing.state.dueAt);
        expect(updated.isMastered, timing.graduates);
        if (i == 0) {
          final early = ReviewTiming.compute(
            updated.reviewState,
            grade: 1,
            now: now,
          );
          expect(early.isEarly, isTrue);
          expect(early.graduates, isFalse);
          expect(early.state.dueAt, updated.reviewState!.dueAt);
        }
        now = updated.reviewState!.dueAt;
      }
      expect((await bank()).isMastered, isTrue);
    },
  );

  test(
    'five thousand misses keep just the open questions and one grade per item',
    () {
      final queue = ReviewSessionQueue<String>(
        initialItems: const ['river', 'green', 'bank'],
        idOf: (v) => v,
      );
      for (int i = 0; i < 5000; i++) {
        expect(
          queue.submitCurrentAnswer(isCorrect: false).shouldWriteSm2,
          i < 3,
        );
        expect(queue.pendingCount, 3);
      }
      for (int i = 0; i < 3; i++) {
        expect(
          queue.submitCurrentAnswer(isCorrect: true).shouldWriteSm2,
          isFalse,
        );
      }
      expect(queue.isFinished, isTrue);
      expect(queue.firstAttemptRememberedCount, 0);
      expect(queue.completedUniqueCount, 3);
    },
  );
}
