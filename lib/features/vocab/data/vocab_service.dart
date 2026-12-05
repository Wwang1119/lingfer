import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/ai/ai_client.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/providers.dart';
import '../../../core/db/vocab_dao.dart';
import '../domain/sm2.dart';

/// Application service coordinating vocabulary saving, AI sense backfill,
/// and SM-2 review persistence (`T3.3` & `T3.4`).
class VocabService {
  VocabService({
    required VocabDao vocabDao,
    required AiClient aiClient,
  })  : _vocabDao = vocabDao,
        _aiClient = aiClient;

  final VocabDao _vocabDao;
  final AiClient _aiClient;
  static const Uuid _uuid = Uuid();

  Future<bool> saveWordToVocab({
    required String lemma,
    required String surface,
    required String sentence,
    required String bookId,
    required String paragraphId,
    required String dictSense,
    String? contextSense,
    DateTime? now,
  }) async {
    final normalizedLemma = lemma.toLowerCase().trim();
    if (normalizedLemma.isEmpty) {
      return false;
    }
    final existing = await _vocabDao.getVocabByLemma(normalizedLemma);
    if (existing != null) {
      return false;
    }

    final timestamp = now ?? DateTime.now();
    final vocabId = _uuid.v4();
    final initialSm2 = Sm2State.initial(timestamp);

    await _vocabDao.addVocabEntryWithInitialReview(
      entry: VocabEntriesCompanion.insert(
        id: vocabId,
        lemma: normalizedLemma,
        surface: surface,
        sentence: sentence,
        bookId: bookId,
        paragraphId: paragraphId,
        dictSense: dictSense,
        contextSense: (contextSense ?? '').trim(),
        createdAt: timestamp,
      ),
      initialReview: ReviewStatesCompanion.insert(
        vocabId: vocabId,
        ease: initialSm2.ease,
        intervalDays: initialSm2.intervalDays,
        repetitions: initialSm2.repetitions,
        dueAt: initialSm2.dueAt,
      ),
    );
    return true;
  }

  /// Backfills missing `contextSense` when a word was saved offline (`T3.3`).
  Future<String?> backfillContextSenseIfNeeded(VocabEntry entry) async {
    if (entry.contextSense.trim().isNotEmpty) {
      return entry.contextSense;
    }
    if (!_aiClient.isConfigured || entry.sentence.trim().isEmpty) {
      return null;
    }
    try {
      final res = await _aiClient.sense(
        word: entry.surface.isNotEmpty ? entry.surface : entry.lemma,
        sentence: entry.sentence,
      );
      if (res.senseZh.isNotEmpty) {
        await _vocabDao.updateContextSense(
          vocabId: entry.id,
          contextSense: res.senseZh,
        );
        return res.senseZh;
      }
    } catch (_) {
      // Remain gracefully offline if AI is unreachable.
    }
    return null;
  }

  Future<Sm2State> submitReviewGrade({
    required VocabWithSource item,
    required int grade,
    DateTime? now,
  }) async {
    final timestamp = now ?? DateTime.now();
    final prev = item.reviewState;
    final currentSm2 = prev != null
        ? Sm2State(
            ease: prev.ease,
            intervalDays: prev.intervalDays,
            repetitions: prev.repetitions,
            dueAt: prev.dueAt,
            lastReviewedAt: prev.lastReviewedAt,
          )
        : Sm2State.initial(timestamp);

    final nextSm2 = Sm2State.next(
      state: currentSm2,
      grade: grade,
      now: timestamp,
    );

    await _vocabDao.upsertReviewState(
      ReviewStatesCompanion.insert(
        vocabId: item.entry.id,
        ease: nextSm2.ease,
        intervalDays: nextSm2.intervalDays,
        repetitions: nextSm2.repetitions,
        dueAt: nextSm2.dueAt,
        lastReviewedAt: Value<DateTime?>(nextSm2.lastReviewedAt),
      ),
    );
    return nextSm2;
  }

  Future<void> deleteVocab(String vocabId) {
    return _vocabDao.deleteVocabEntry(vocabId);
  }
}

final vocabServiceProvider = Provider<VocabService>((ref) {
  return VocabService(
    vocabDao: ref.watch(vocabDaoProvider),
    aiClient: ref.watch(aiClientProvider),
  );
});
