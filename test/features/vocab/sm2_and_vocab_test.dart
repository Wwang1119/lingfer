import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/tables.dart';
import 'package:lingfer/core/db/vocab_dao.dart';
import 'package:lingfer/features/lexicon/data/lexicon_repository.dart';
import 'package:lingfer/features/lexicon/domain/gloss_selector.dart';
import 'package:lingfer/features/lexicon/domain/lexicon_models.dart';
import 'package:lingfer/features/vocab/data/vocab_service.dart';
import 'package:lingfer/features/vocab/domain/review_quiz_engine.dart';
import 'package:lingfer/features/vocab/domain/sm2.dart';

void main() {
  test('T3.4 SM-2 covers grades 1/3/4/5, ease floor 1.3, and 04:00 local boundary', () {
    // 03:30 AM local belongs to previous calendar date's 04:00 anchor
    final beforeFourAm = DateTime(2026, 12, 5, 3, 30);
    final afterFourAm = DateTime(2026, 12, 5, 4, 15);
    expect(Sm2State.logicalDayAnchor(beforeFourAm), DateTime(2026, 12, 4, 4));
    expect(Sm2State.logicalDayAnchor(afterFourAm), DateTime(2026, 12, 5, 4));

    var s = Sm2State.initial(afterFourAm);
    expect(s.ease, 2.5);

    // 1st review grade 4 -> interval 1 day, reps 1
    s = Sm2State.next(state: s, grade: 4, now: afterFourAm);
    expect(s.repetitions, 1);
    expect(s.intervalDays, 1);
    expect(s.dueAt, DateTime(2026, 12, 6, 4));

    // 2nd review grade 5 -> interval 6 days, reps 2, ease rises
    s = Sm2State.next(
      state: s,
      grade: 5,
      now: DateTime(2026, 12, 6, 9),
    );
    expect(s.repetitions, 2);
    expect(s.intervalDays, 6);
    expect(s.ease, greaterThan(2.5));

    // 3rd review grade 3 -> interval = round(6 * ease)
    s = Sm2State.next(
      state: s,
      grade: 3,
      now: DateTime(2026, 12, 12, 10),
    );
    expect(s.repetitions, 3);
    expect(s.intervalDays, greaterThanOrEqualTo(14));

    // Grade 1 resets repetitions to 0 and interval to 1 day, clamping ease >= 1.3
    for (var i = 0; i < 10; i++) {
      s = Sm2State.next(state: s, grade: 1, now: afterFourAm);
    }
    expect(s.repetitions, 0);
    expect(s.intervalDays, 1);
    expect(s.ease, 1.3);
  });

  test('T3.3 & T3.4 offline vocab save, backfill, cloze blanking, and mid-session persistence', () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);

    final offlineAi = AiClient(vocabDao: db.vocabDao, proxyUrl: '', appSecret: '');
    final offlineService = VocabService(vocabDao: db.vocabDao, aiClient: offlineAi);

    final now = DateTime(2026, 12, 5, 10);
    final saved = await offlineService.saveWordToVocab(
      lemma: 'ubiquitous',
      surface: 'Ubiquitous',
      sentence: 'Ubiquitous computing reshaped daily habits.',
      bookId: 'book-1',
      paragraphId: 'p-1',
      dictSense: 'adj. 无所不在的',
      now: now,
    );
    expect(saved, isTrue);

    // Duplicate lemma does not insert twice
    final duplicate = await offlineService.saveWordToVocab(
      lemma: 'ubiquitous',
      surface: 'ubiquitous',
      sentence: 'Another sentence.',
      bookId: 'book-1',
      paragraphId: 'p-2',
      dictSense: 'adj. 无所不在的',
      now: now,
    );
    expect(duplicate, isFalse);

    expect(
      buildClozeSentence(
        sentence: 'Ubiquitous computing reshaped daily habits.',
        surface: 'Ubiquitous',
        lemma: 'ubiquitous',
      ),
      '______ computing reshaped daily habits.',
    );

    // Backfill contextSense when online later
    final onlineAi = AiClient(
      vocabDao: db.vocabDao,
      httpClient: MockClient(
        (_) async => http.Response.bytes(
          utf8.encode(
            jsonEncode(<String, dynamic>{'sense_zh': '随处可见的', 'pos': 'adj.'}),
          ),
          200,
        ),
      ),
      proxyUrl: 'https://proxy.example.com',
      appSecret: 'sec',
      fixedInstallId: '550e8400-e29b-41d4-a716-446655440000',
    );
    final onlineService = VocabService(vocabDao: db.vocabDao, aiClient: onlineAi);

    final dueBefore = await db.vocabDao.getDueReviews(asOf: now);
    expect(dueBefore, hasLength(1));
    expect(dueBefore.single.entry.contextSense, isEmpty);

    final backfilled = await onlineService.backfillContextSenseIfNeeded(
      dueBefore.single.entry,
    );
    expect(backfilled, '随处可见的');

    // Grade item and verify re-entering review session no longer shows it due today
    await onlineService.submitReviewGrade(
      item: dueBefore.single,
      grade: 4,
      now: now,
    );
    final dueAfter = await db.vocabDao.getDueReviews(asOf: now);
    expect(dueAfter, isEmpty);
  });

  test('A1 empty sentence backfill & abbreviation-safe extraction + A2 mastered/relearn flow', () async {
    // Abbreviation safety: Mr. / O. Henry / 1.87 should not truncate sentence
    const magiPara =
        'One dollar and 1.87 cents. Mrs. Young counted the austere coins carefully.';
    final idx = magiPara.indexOf('austere');
    final extracted = extractSentenceAroundOffset(magiPara, idx);
    expect(extracted, 'Mrs. Young counted the austere coins carefully.');

    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final now = DateTime(2026, 12, 5, 11);

    await db.booksDao.insertBookWithContent(
      book: BooksCompanion.insert(
        id: 'b-magi',
        title: 'The Gift of the Magi',
        author: 'O. Henry',
        sourceType: 'epub',
        filePath: '/tmp/magi.epub',
        addedAt: now,
      ),
      chapterEntries: <ChaptersCompanion>[
        ChaptersCompanion.insert(
          id: 'ch-1',
          bookId: 'b-magi',
          index: 0,
          title: 'Chapter 1',
        ),
      ],
      paragraphEntries: <ParagraphsCompanion>[
        ParagraphsCompanion.insert(
          id: 'para-1',
          bookId: 'b-magi',
          chapterId: 'ch-1',
          index: 0,
          content: magiPara,
        ),
      ],
    );

    final svc = VocabService(
      vocabDao: db.vocabDao,
      aiClient: AiClient(vocabDao: db.vocabDao, proxyUrl: '', appSecret: ''),
    );

    // Save with empty sentence -> auto-fills from `para-1`
    await svc.saveWordToVocab(
      lemma: 'austere',
      surface: 'austere',
      sentence: '',
      bookId: 'b-magi',
      paragraphId: 'para-1',
      dictSense: 'adj. 严峻的；简朴的',
      now: now,
    );
    var savedItem = (await db.vocabDao.getAllVocabWithSource()).single;
    expect(savedItem.entry.sentence, 'Mrs. Young counted the austere coins carefully.');
    expect(savedItem.entry.status, VocabStatus.learning);

    // Mark known -> transitions to `mastered` and removes from active learning lemmas
    await svc.markWordKnownOrMastered('austere', now: now);
    expect(await db.vocabDao.getKnownLemmas(), contains('austere'));
    expect(await db.vocabDao.watchVocabLemmas().first, isNot(contains('austere')));
    savedItem = (await db.vocabDao.getAllVocabWithSource()).single;
    expect(savedItem.entry.status, VocabStatus.mastered);

    // Relearn -> moves back to `learning` and removes from `known_words`
    await svc.relearnVocabEntry(savedItem.entry, now: now);
    expect(await db.vocabDao.getKnownLemmas(), isNot(contains('austere')));
    expect(await db.vocabDao.watchVocabLemmas().first, contains('austere'));
  });

  test('A4 review quiz choices enforce <=5 chars, no shared Han chars, and first-attempt-only SM-2 re-queue', () {
    final lexicon = InMemoryLexiconDataSource(
      entries: const <String, LexiconEntry>{
        'ubiquitous': LexiconEntry(
          word: 'ubiquitous',
          phonetic: 'juːˈbɪkwɪtəs',
          level: 7,
          frq: 8148,
          shortZh: '无所不在的',
          fullZh: 'adj. 无所不在的（普遍存在的）',
        ),
        'omnipresent': LexiconEntry(
          word: 'omnipresent',
          phonetic: '',
          level: 7,
          frq: 9000,
          shortZh: '无处不在的', // shares '无','在','的' -> MUST BE EXCLUDED!
          fullZh: 'adj. 无处不在的',
        ),
        'austere': LexiconEntry(
          word: 'austere',
          phonetic: '',
          level: 7,
          frq: 9500,
          shortZh: '严峻肃穆',
          fullZh: 'adj. 严峻肃穆（简朴）',
        ),
        'poignant': LexiconEntry(
          word: 'poignant',
          phonetic: '',
          level: 7,
          frq: 9600,
          shortZh: '辛酸悲切',
          fullZh: 'adj. 辛酸悲切',
        ),
        'lucid': LexiconEntry(
          word: 'lucid',
          phonetic: '',
          level: 7,
          frq: 9700,
          shortZh: '清晰明了',
          fullZh: 'adj. 清晰明了',
        ),
      },
    );

    final choices = buildReviewQuizChoices(
      lemma: 'ubiquitous',
      contextSense: 'adj. 无所不在的（常见）',
      dictSense: 'adj. 无所不在的',
      lexicon: lexicon,
      randomSeed: 42,
    );

    expect(choices, hasLength(4));
    expect(choices.where((c) => c.isCorrect), hasLength(1));
    expect(choices.any((c) => c.text == '无处不在的'), isFalse);
    for (var i = 0; i < choices.length; i++) {
      expect(choices[i].text.runes.length, lessThanOrEqualTo(5));
      expect(choices[i].text.contains('adj.'), isFalse);
      expect(choices[i].text.contains('（'), isFalse);
      for (var j = i + 1; j < choices.length; j++) {
        expect(sharesAnyHanCharacter(choices[i].text, choices[j].text), isFalse);
      }
    }

    // Queue re-test logic: 5 items ['w1','w2','w3','w4','w5']
    final q = ReviewSessionQueue<String>(
      initialItems: const <String>['w1', 'w2', 'w3', 'w4', 'w5'],
      idOf: (s) => s,
    );
    // Answer 'w1' wrong -> writes SM-2 grade 1, re-queued 3 items later (after w2, w3, w4)
    final r1 = q.submitCurrentAnswer(isCorrect: false);
    expect(r1.shouldWriteSm2, isTrue);
    expect(r1.sm2Grade, 1);

    expect(q.current, 'w2');
    expect(q.submitCurrentAnswer(isCorrect: true).shouldWriteSm2, isTrue);
    expect(q.current, 'w3');
    expect(q.submitCurrentAnswer(isCorrect: true).shouldWriteSm2, isTrue);
    expect(q.current, 'w4');
    expect(q.submitCurrentAnswer(isCorrect: true).shouldWriteSm2, isTrue);

    // Now 'w1' re-appears (3 items after first attempt!) as a requeued item
    expect(q.current, 'w1');
    expect(q.isCurrentRequeued, isTrue);
    // Answering 'w1' right on re-test does NOT write SM-2 again!
    final rRequeue = q.submitCurrentAnswer(isCorrect: true);
    expect(rRequeue.shouldWriteSm2, isFalse);

    expect(q.current, 'w5');
    q.submitCurrentAnswer(isCorrect: true);
    expect(q.isFinished, isTrue);
    expect(q.firstAttemptRememberedCount, 4);
  });

  test('V2.6 P0-4 (R16): VocabService flags suspectMerged words, allows state-of-the-art, and supports rename & split', () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);

    final svc = VocabService(
      vocabDao: db.vocabDao,
      aiClient: AiClient(vocabDao: db.vocabDao, proxyUrl: '', appSecret: ''),
    );
    final lexicon = InMemoryLexiconDataSource(
      stopwords: const <String>{'of', 'the'},
      entries: const <String, LexiconEntry>{
        'state': LexiconEntry(
          word: 'state',
          phonetic: '',
          level: 2,
          frq: 500,
          shortZh: '状态',
          fullZh: 'n. 状态',
        ),
        'art': LexiconEntry(
          word: 'art',
          phonetic: '',
          level: 1,
          frq: 400,
          shortZh: '艺术',
          fullZh: 'n. 艺术；技术',
        ),
        'superpixel': LexiconEntry(
          word: 'superpixel',
          phonetic: '',
          level: 8,
          frq: 18000,
          shortZh: '超像素',
          fullZh: 'n. 超像素',
        ),
        'guided': LexiconEntry(
          word: 'guided',
          phonetic: '',
          level: 4,
          frq: 3200,
          shortZh: '引导的',
          fullZh: 'adj. 引导的',
        ),
      },
    );

    final now = DateTime(2026, 12, 7);
    await db.into(db.books).insert(
          BooksCompanion.insert(
            id: 'b-p04',
            title: 'Paper',
            author: 'Author',
            sourceType: 'pdf',
            filePath: '/tmp/p.pdf',
            addedAt: now,
          ),
        );

    // 1. Glued unknown >12-char string triggers suspectMerged unless forceSave=true
    final blocked = await svc.saveWordToVocabChecked(
      lemma: 'superpixelguided',
      surface: 'superpixelguided',
      sentence: 'Superpixel-guided attack improves transferability.',
      bookId: 'b-p04',
      paragraphId: 'p1',
      dictSense: '',
      lexicon: lexicon,
      now: now,
    );
    expect(blocked, VocabSaveOutcome.suspectMerged);
    expect(await db.vocabDao.getAllVocabWithSource(), isEmpty);

    // 2. Hyphenated compound `state-of-the-art` where parts exist in lexicon is NOT flagged!
    final hyphenOk = await svc.saveWordToVocabChecked(
      lemma: 'state-of-the-art',
      surface: 'state-of-the-art',
      sentence: 'Outperforms state-of-the-art baselines.',
      bookId: 'b-p04',
      paragraphId: 'p1',
      dictSense: '',
      lexicon: lexicon,
      now: now,
    );
    expect(hyphenOk, VocabSaveOutcome.saved);

    // 3. Force-saved glued entry can be renamed or split into two clean entries
    await svc.saveWordToVocabChecked(
      lemma: 'superpixelguided',
      surface: 'superpixelguided',
      sentence: 'Superpixel-guided attack.',
      bookId: 'b-p04',
      paragraphId: 'p1',
      dictSense: '',
      lexicon: lexicon,
      forceSave: true,
      now: now,
    );
    final gluedRow = (await db.vocabDao.getAllVocabWithSource())
        .firstWhere((e) => e.entry.lemma == 'superpixelguided');

    final splitCount = await svc.splitVocabEntry(
      oldEntry: gluedRow.entry,
      spaceSeparatedWords: 'superpixel guided',
      lexicon: lexicon,
      now: now,
    );
    expect(splitCount, 2);

    final afterSplit = await db.vocabDao.getAllVocabWithSource();
    final lemmas = afterSplit.map((e) => e.entry.lemma).toSet();
    expect(lemmas, isNot(contains('superpixelguided')));
    expect(lemmas, containsAll(<String>['superpixel', 'guided']));

    final guidedRow =
        afterSplit.firstWhere((e) => e.entry.lemma == 'guided').entry;
    await svc.replaceVocabWord(
      oldEntry: guidedRow,
      correctedWord: 'state',
      lexicon: lexicon,
      now: now,
    );
    final afterRename =
        (await db.vocabDao.getAllVocabWithSource()).map((e) => e.entry.lemma).toSet();
    expect(afterRename, isNot(contains('guided')));
    expect(afterRename, contains('state'));
  });

  test(
    'L3 mastered word active re-lookup preserves manual/auto choice, offers relearn & polysemous new-usage saving, and batches window signals',
    () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      final svc = VocabService(
        vocabDao: db.vocabDao,
        aiClient: AiClient(vocabDao: db.vocabDao, proxyUrl: '', appSecret: ''),
      );
      final day1 = DateTime(2026, 12, 10, 10);
      await db.into(db.books).insert(
            BooksCompanion.insert(
              id: 'b-l3',
              title: 'Statistical Paper',
              author: 'Lee',
              sourceType: 'pdf',
              filePath: '/tmp/stat.pdf',
              addedAt: day1,
            ),
          );

      // 1. Save Sense 1 ("统计显著") and graduate to auto-mastered (>= 21 days interval)
      await svc.saveWordToVocab(
        lemma: 'significant',
        surface: 'significant',
        sentence: 'The difference was statistically significant.',
        bookId: 'b-l3',
        paragraphId: 'p-stat',
        dictSense: 'adj. 显著的；重要的',
        contextSense: '统计显著的',
        now: day1,
      );
      var item = (await db.vocabDao.getVocabWithSourceByLemma('significant'))!;
      await db.vocabDao.upsertReviewState(
        ReviewStatesCompanion.insert(
          vocabId: item.entry.id,
          ease: 2.6,
          intervalDays: 10,
          repetitions: 2,
          dueAt: day1,
        ),
      );
      item = (await db.vocabDao.getVocabWithSourceByLemma('significant'))!;
      final gradSm2 = await svc.submitReviewGrade(
        item: item,
        grade: 5,
        now: day1,
      );
      expect(gradSm2.intervalDays, greaterThanOrEqualTo(21));

      item = (await db.vocabDao.getVocabWithSourceByLemma('significant'))!;
      expect(item.isMastered, isTrue);
      expect(await db.vocabDao.getKnownLemmas(), contains('significant'));

      // 2. Actively look up `significant` across 2 distinct study days:
      // MUST NOT silently overwrite `mastered` or remove from `known_words`!
      await svc.recordActiveWordLookup(
        lemma: 'significant',
        surface: 'significant',
        bookId: 'b-l3',
        now: day1,
      );
      final day2 = DateTime(2026, 12, 11, 14);
      await svc.recordActiveWordLookup(
        lemma: 'significant',
        surface: 'significant',
        bookId: 'b-l3',
        now: day2,
      );
      expect(
        await db.vocabDao.getKnownLemmas(),
        contains('significant'),
        reason: 'Active lookup must never silently override mastered/known state',
      );
      final profileAfterLookups =
          (await db.vocabDao.getVocabProfile('significant'))!;
      expect(profileAfterLookups.userState, VocabProfileUserState.mastered);
      expect(profileAfterLookups.stateSource, VocabStateSource.algorithm);

      // 3. Same sentence offers `sameContextSaved` (paired with `重新学习` button),
      // while a polysemous second usage ("重要的") offers `canAddContext` (`＋ 再存这个例句`)!
      item = (await db.vocabDao.getVocabWithSourceByLemma('significant'))!;
      expect(
        VocabService.evaluateLookupSaveState(
          existing: item,
          bookId: 'b-l3',
          paragraphId: 'p-stat',
          sentence: 'The difference was statistically significant.',
        ),
        LookupVocabSaveState.sameContextSaved,
      );
      expect(
        VocabService.evaluateLookupSaveState(
          existing: item,
          bookId: 'b-l3',
          paragraphId: 'p-contrib',
          sentence: 'She made a significant contribution.',
        ),
        LookupVocabSaveState.canAddContext,
      );

      // Saving the new usage preserves Context 1, adds Context 2, and moves back to `learning`
      final addOutcome = await svc.saveWordToVocabChecked(
        lemma: 'significant',
        surface: 'significant',
        sentence: 'She made a significant contribution.',
        bookId: 'b-l3',
        paragraphId: 'p-contrib',
        dictSense: 'adj. 显著的；重要的',
        contextSense: '重大的；重要的',
        allowAdditionalContext: true,
        now: day2,
      );
      expect(addOutcome, VocabSaveOutcome.contextAdded);

      item = (await db.vocabDao.getVocabWithSourceByLemma('significant'))!;
      expect(item.contexts, hasLength(2));
      expect(item.isMastered, isFalse);
      expect(await db.vocabDao.getKnownLemmas(), isNot(contains('significant')));

      // 4. Window batch query loads candidate signals in one batched call without per-word reads
      final candidates = extractWindowCandidateLemmasFromTexts(const <String>[
        'Significant contributions reshaped methodologies.',
      ]);
      expect(candidates, contains('significant'));
      final batchSignals = await db.vocabDao.getAdaptiveSignalsForLemmasBatch(
        candidates,
        asOf: day2,
      );
      expect(batchSignals['significant'], isNotNull);
      expect(batchSignals['significant']!.lookupDays14d, 2);
      expect(batchSignals['significant']!.needsExtraHelp, isTrue);
    },
  );
}
