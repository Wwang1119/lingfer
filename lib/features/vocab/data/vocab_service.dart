import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/ai/ai_client.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/providers.dart';
import '../../../core/db/tables.dart';
import '../../../core/db/vocab_dao.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../domain/review_timing.dart';
import '../domain/sm2.dart';
import 'vocab_repair_helpers.dart';

export 'vocab_repair_helpers.dart';

part 'lookup_memory.dart';
part 'vocab_grading.dart';

/// A visible card changed or was removed before its grade could be committed.
class ReviewSnapshotChanged implements Exception {
  const ReviewSnapshotChanged();
}

enum VocabSaveOutcome { saved, contextAdded, duplicate, suspectMerged }

/// Application service coordinating multi-context vocabulary saving (`L1`),
/// `learning/mastered` lifecycle (`A2`), sense-provenance tracking
/// (`dictionary` / `ai` / `user`), and SM-2 review.
class VocabService {
  VocabService({required this.vocabDao, required AiClient aiClient})
    : _aiClient = aiClient;

  final VocabDao vocabDao;
  final AiClient _aiClient;
  static const Uuid _uuid = Uuid();

  static const int graduationIntervalDays = ReviewTiming.graduationIntervalDays;

  static LookupVocabSaveState evaluateLookupSaveState({
    required VocabWithSource? existing,
    required String bookId,
    required String paragraphId,
    required String sentence,
  }) => computeLookupVocabSaveState(
    existing: existing,
    bookId: bookId,
    paragraphId: paragraphId,
    sentence: sentence,
  );

  static bool isSuspectMergedWord({
    required String surface,
    required String lemma,
    required LexiconDataSource? lexicon,
    bool nativeSuspectFlag = false,
  }) => checkIsSuspectMergedWord(
    surface: surface,
    lemma: lemma,
    lexicon: lexicon,
    nativeSuspectFlag: nativeSuspectFlag,
  );

  Future<VocabSaveOutcome> saveWordToVocabChecked({
    required String lemma,
    required String surface,
    required String sentence,
    required String bookId,
    required String paragraphId,
    required String dictSense,
    String? contextSense,
    String? senseSource,
    LexiconDataSource? lexicon,
    bool nativeSuspectFlag = false,
    bool forceSave = false,
    bool allowAdditionalContext = false,
    DateTime? now,
  }) async {
    if (!forceSave &&
        isSuspectMergedWord(
          surface: surface,
          lemma: lemma,
          lexicon: lexicon,
          nativeSuspectFlag: nativeSuspectFlag,
        )) {
      return VocabSaveOutcome.suspectMerged;
    }
    return _saveOrAttachContext(
      lemma: lemma,
      surface: surface,
      sentence: sentence,
      bookId: bookId,
      paragraphId: paragraphId,
      dictSense: dictSense,
      contextSense: contextSense,
      senseSource: senseSource,
      allowAdditionalContext: allowAdditionalContext,
      now: now,
    );
  }

  Future<bool> saveWordToVocab({
    required String lemma,
    required String surface,
    required String sentence,
    required String bookId,
    required String paragraphId,
    required String dictSense,
    String? contextSense,
    String? senseSource,
    bool allowAdditionalContext = false,
    DateTime? now,
  }) async {
    final outcome = await _saveOrAttachContext(
      lemma: lemma,
      surface: surface,
      sentence: sentence,
      bookId: bookId,
      paragraphId: paragraphId,
      dictSense: dictSense,
      contextSense: contextSense,
      senseSource: senseSource,
      allowAdditionalContext: allowAdditionalContext,
      now: now,
    );
    return outcome == VocabSaveOutcome.saved ||
        outcome == VocabSaveOutcome.contextAdded;
  }

  Future<VocabSaveOutcome> _saveOrAttachContext({
    required String lemma,
    required String surface,
    required String sentence,
    required String bookId,
    required String paragraphId,
    required String dictSense,
    String? contextSense,
    String? senseSource,
    required bool allowAdditionalContext,
    DateTime? now,
  }) => vocabDao.transaction(() async {
    final normalizedLemma = lemma.toLowerCase().trim();
    if (normalizedLemma.isEmpty) return VocabSaveOutcome.duplicate;
    final timestamp = now ?? DateTime.now();

    final resolvedSentence = await resolveSavedVocabSentence(
      vocabDao: vocabDao,
      rawSentence: sentence,
      bookId: bookId,
      paragraphId: paragraphId,
      surface: surface,
      lemma: normalizedLemma,
    );
    final cleanCtxSense = (contextSense ?? '').trim();
    final resolvedSource =
        senseSource ??
        (cleanCtxSense.isNotEmpty
            ? VocabSenseSource.ai
            : (dictSense.trim().isNotEmpty
                  ? VocabSenseSource.dictionary
                  : VocabSenseSource.none));

    final existingWithSrc = await vocabDao.getVocabWithSourceByLemma(
      normalizedLemma,
    );
    if (existingWithSrc != null) {
      final existing = existingWithSrc.entry;
      final sameContext = hasMatchingSavedContext(
        existing: existingWithSrc,
        bookId: bookId,
        paragraphId: paragraphId,
        sentence: resolvedSentence,
      );

      if (sameContext || !allowAdditionalContext) {
        if (existing.status == VocabStatus.mastered) {
          await vocabDao.relearnVocab(
            vocabId: existing.id,
            lemma: normalizedLemma,
            dueAt: Sm2State.logicalDayAnchor(timestamp),
          );
          return VocabSaveOutcome.saved;
        }
        return VocabSaveOutcome.duplicate;
      }

      final snapTitle = (await vocabDao.getBookTitleById(bookId)) ?? '';
      await vocabDao.insertVocabContext(
        contextCompanion: VocabContextsCompanion.insert(
          id: _uuid.v4(),
          vocabId: existing.id,
          surface: surface.trim().isNotEmpty ? surface.trim() : normalizedLemma,
          sentence: resolvedSentence,
          bookId: bookId,
          bookTitleSnapshot: Value<String>(snapTitle),
          paragraphId: paragraphId,
          contextSense: cleanCtxSense,
          senseSource: Value<String>(resolvedSource),
          createdAt: timestamp,
        ),
        makePrimary: existingWithSrc.contexts.isEmpty,
      );
      if (existing.status == VocabStatus.mastered) {
        await vocabDao.relearnVocab(
          vocabId: existing.id,
          lemma: normalizedLemma,
          dueAt: Sm2State.logicalDayAnchor(timestamp),
        );
      }
      return VocabSaveOutcome.contextAdded;
    }

    final vocabId = _uuid.v4();
    final initialSm2 = Sm2State.initial(timestamp);
    final snapTitle = (await vocabDao.getBookTitleById(bookId)) ?? '';
    final cleanSurface = surface.trim().isNotEmpty
        ? surface.trim()
        : normalizedLemma;

    await vocabDao.addVocabEntryWithInitialReview(
      entry: VocabEntriesCompanion.insert(
        id: vocabId,
        lemma: normalizedLemma,
        surface: cleanSurface,
        sentence: resolvedSentence,
        bookId: bookId,
        paragraphId: paragraphId,
        dictSense: dictSense,
        contextSense: cleanCtxSense,
        senseSource: Value<String>(resolvedSource),
        createdAt: timestamp,
      ),
      initialReview: ReviewStatesCompanion.insert(
        vocabId: vocabId,
        ease: initialSm2.ease,
        intervalDays: initialSm2.intervalDays,
        repetitions: initialSm2.repetitions,
        dueAt: initialSm2.dueAt,
      ),
      initialContext:
          (resolvedSentence.isNotEmpty ||
              bookId.trim().isNotEmpty ||
              paragraphId.trim().isNotEmpty)
          ? VocabContextsCompanion.insert(
              id: _uuid.v4(),
              vocabId: vocabId,
              surface: cleanSurface,
              sentence: resolvedSentence,
              bookId: bookId,
              bookTitleSnapshot: Value<String>(snapTitle),
              paragraphId: paragraphId,
              contextSense: cleanCtxSense,
              senseSource: Value<String>(resolvedSource),
              isPrimary: const Value<bool>(true),
              createdAt: timestamp,
            )
          : null,
    );
    return VocabSaveOutcome.saved;
  });

  Future<void> markWordKnownOrMastered(String lemma, {DateTime? now}) =>
      vocabDao.markWordKnown(lemma, now ?? DateTime.now());

  Future<void> relearnVocabEntry(VocabEntry entry, {DateTime? now}) =>
      vocabDao.relearnVocab(
        vocabId: entry.id,
        lemma: entry.lemma,
        dueAt: Sm2State.logicalDayAnchor(now ?? DateTime.now()),
      );

  Future<void> _checkSavedCard(
    VocabWithSource expected, {
    required bool checkExamples,
  }) async {
    final current = await vocabDao.getVocabWithSourceById(expected.entry.id);
    if (current == null ||
        current.entry.lemma != expected.entry.lemma ||
        current.entry.status != expected.entry.status ||
        current.reviewState != expected.reviewState ||
        (checkExamples &&
            (current.entry != expected.entry ||
                !listEquals(current.contexts, expected.contexts)))) {
      throw const ReviewSnapshotChanged();
    }
  }

  /// Re-read after confirmation so a stale tile cannot discard a new example,
  /// reset a freshly reviewed card or mark a renamed word as known.
  Future<void> deleteSavedCard(VocabWithSource expected) =>
      vocabDao.transaction(() async {
        await _checkSavedCard(expected, checkExamples: true);
        await vocabDao.deleteVocabEntry(expected.entry.id);
      });

  Future<void> toggleSavedCard(VocabWithSource expected, {DateTime? now}) =>
      vocabDao.transaction(() async {
        await _checkSavedCard(expected, checkExamples: false);
        if (expected.isMastered) {
          await relearnVocabEntry(expected.entry, now: now);
        } else {
          await markWordKnownOrMastered(expected.entry.lemma, now: now);
        }
      });

  /// A sheet opened before sync may still refer to a standalone marker
  /// after this word has become a saved and graded card.
  Future<void> undoStandalone(VocabProfile expected) =>
      vocabDao.transaction(() async {
        final latest = await vocabDao.getStandaloneKnownProfiles(
          lemma: expected.lemma,
        );
        if (latest.length != 1 || latest.single != expected) {
          throw const ReviewSnapshotChanged();
        }
        await vocabDao.unmarkWordKnown(expected.lemma);
      });

  Future<String?> backfillContextSenseIfNeeded(
    VocabEntry entry, {
    VocabContext? targetContext,
    bool allowOnlineAi = true,
  }) => performBackfillContextSense(
    vocabDao: vocabDao,
    aiClient: _aiClient,
    entry: entry,
    targetContext: targetContext,
    allowOnlineAi: allowOnlineAi,
  );

  Future<Sm2State> submitReviewGrade({
    required VocabWithSource item,
    required int grade,
    bool forceMastered = false,
    DateTime? now,
  }) async {
    return vocabDao.transaction(() async {
      final fresh = await vocabDao.getVocabWithSourceById(item.entry.id);
      if (fresh == null ||
          fresh.entry.lemma != item.entry.lemma ||
          fresh.entry.status != item.entry.status ||
          fresh.reviewState != item.reviewState) {
        throw const ReviewSnapshotChanged();
      }
      return _grade(
        item: fresh,
        grade: grade,
        forceMastered: forceMastered,
        timestamp: now ?? DateTime.now(),
      );
    });
  }

  Future<void> setPrimaryContext({
    required String vocabId,
    required String contextId,
    VocabContext? expected,
  }) => vocabDao.setPrimaryVocabContext(
    vocabId: vocabId,
    contextId: contextId,
    expected: expected,
  );

  Future<void> deleteSingleContext({
    required String vocabId,
    required String contextId,
    VocabContext? expected,
  }) => vocabDao.deleteVocabContext(
    vocabId: vocabId,
    contextId: contextId,
    expected: expected,
  );

  Future<void> deleteVocab(String vocabId) =>
      vocabDao.deleteVocabEntry(vocabId);
}

final vocabServiceProvider = Provider<VocabService>((ref) {
  return VocabService(
    vocabDao: ref.watch(vocabDaoProvider),
    aiClient: ref.watch(aiClientProvider),
  );
});
