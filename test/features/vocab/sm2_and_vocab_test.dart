import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/features/vocab/data/vocab_service.dart';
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
}
