import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/ai/ai_client.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/providers.dart';
import '../../../core/db/tables.dart';
import '../../../core/db/vocab_dao.dart';
import '../../lexicon/domain/gloss_selector.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../domain/review_quiz_engine.dart';
import '../domain/sm2.dart';

enum VocabSaveOutcome { saved, duplicate, suspectMerged }

/// Application service coordinating vocabulary saving, empty-sentence repair (`A1`),
/// `learning/mastered` lifecycle (`A2`), AI sense backfill, and SM-2 persistence (`T3.3`–`T3.4`).
class VocabService {
  VocabService({
    required VocabDao vocabDao,
    required AiClient aiClient,
  })  : _vocabDao = vocabDao,
        _aiClient = aiClient;

  final VocabDao _vocabDao;
  final AiClient _aiClient;
  static const Uuid _uuid = Uuid();

  static const int graduationIntervalDays = 21;

  static bool isSuspectMergedWord({
    required String surface,
    required String lemma,
    required LexiconDataSource? lexicon,
    bool nativeSuspectFlag = false,
  }) {
    if (lexicon == null) return nativeSuspectFlag;
    final cleanSurface = surface.trim();
    final lowerSurface = cleanSurface.toLowerCase();
    final lowerLemma = lemma.trim().toLowerCase();
    if (lexicon.lookup(lowerLemma) != null ||
        lexicon.lookup(lowerSurface) != null) {
      return false;
    }
    if (cleanSurface.contains('-')) {
      final parts = cleanSurface
          .split('-')
          .map((s) => s.trim().toLowerCase())
          .where((s) => s.isNotEmpty)
          .toList();
      if (parts.length >= 2 &&
          parts.every(
            (p) =>
                lexicon.stopwords.contains(p) ||
                lexicon.lookup(p) != null ||
                lexicon.lemmaOf(p) != null,
          )) {
        return false;
      }
    }
    return cleanSurface.length > 12 || nativeSuspectFlag;
  }

  Future<VocabSaveOutcome> saveWordToVocabChecked({
    required String lemma,
    required String surface,
    required String sentence,
    required String bookId,
    required String paragraphId,
    required String dictSense,
    String? contextSense,
    LexiconDataSource? lexicon,
    bool nativeSuspectFlag = false,
    bool forceSave = false,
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
    final ok = await saveWordToVocab(
      lemma: lemma,
      surface: surface,
      sentence: sentence,
      bookId: bookId,
      paragraphId: paragraphId,
      dictSense: dictSense,
      contextSense: contextSense,
      now: now,
    );
    return ok ? VocabSaveOutcome.saved : VocabSaveOutcome.duplicate;
  }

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
    final timestamp = now ?? DateTime.now();
    final existing = await _vocabDao.getVocabByLemma(normalizedLemma);
    if (existing != null) {
      if (existing.status == VocabStatus.mastered) {
        await _vocabDao.relearnVocab(
          vocabId: existing.id,
          lemma: normalizedLemma,
          dueAt: Sm2State.logicalDayAnchor(timestamp),
        );
        return true;
      }
      return false;
    }

    var resolvedSentence = sentence.trim();
    if (!hasUsableContextSentence(resolvedSentence) &&
        paragraphId.trim().isNotEmpty) {
      final paraText = await _vocabDao.getParagraphTextById(paragraphId);
      if (paraText != null && paraText.trim().isNotEmpty) {
        final span = locateTargetWordSpan(
          sentence: paraText,
          surface: surface,
          lemma: normalizedLemma,
        );
        resolvedSentence = extractSentenceAroundOffset(
          paraText,
          span?.$1 ?? 0,
        );
      }
    }

    final vocabId = _uuid.v4();
    final initialSm2 = Sm2State.initial(timestamp);

    await _vocabDao.addVocabEntryWithInitialReview(
      entry: VocabEntriesCompanion.insert(
        id: vocabId,
        lemma: normalizedLemma,
        surface: surface,
        sentence: resolvedSentence,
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

  /// Repairs legacy/empty `sentence` rows in `vocab_entries` using `paragraphId` (`A1`).
  Future<int> repairEmptySentences() async {
    final all = await _vocabDao.getAllVocabWithSource();
    var repaired = 0;
    for (final item in all) {
      final e = item.entry;
      if (hasUsableContextSentence(e.sentence) || e.paragraphId.trim().isEmpty) {
        continue;
      }
      final paraText = await _vocabDao.getParagraphTextById(e.paragraphId);
      if (paraText == null || paraText.trim().isEmpty) {
        continue;
      }
      final span = locateTargetWordSpan(
        sentence: paraText,
        surface: e.surface,
        lemma: e.lemma,
      );
      final extracted = extractSentenceAroundOffset(paraText, span?.$1 ?? 0);
      if (extracted.isNotEmpty && extracted != e.sentence) {
        await _vocabDao.updateVocabSentence(
          vocabId: e.id,
          sentence: extracted,
        );
        repaired++;
      }
    }
    return repaired;
  }

  /// Marks a word known/mastered (`A2`): writes `known_words` and, if present
  /// in `vocab_entries`, transitions `status = mastered`.
  Future<void> markWordKnownOrMastered(String lemma, {DateTime? now}) {
    return _vocabDao.markWordKnown(lemma, now ?? DateTime.now());
  }

  /// Moves a `mastered` vocab entry back to `learning` and removes it from `known_words` (`A2` & `A3`).
  Future<void> relearnVocabEntry(VocabEntry entry, {DateTime? now}) {
    final ts = now ?? DateTime.now();
    return _vocabDao.relearnVocab(
      vocabId: entry.id,
      lemma: entry.lemma,
      dueAt: Sm2State.logicalDayAnchor(ts),
    );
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
    bool forceMastered = false,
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

    // Auto-graduate to `mastered` on manual mastery or interval >= 21 days (`A2`)
    if (forceMastered || nextSm2.intervalDays >= graduationIntervalDays) {
      await _vocabDao.markWordKnown(item.entry.lemma, timestamp);
    }

    return nextSm2;
  }

  Future<void> deleteVocab(String vocabId) {
    return _vocabDao.deleteVocabEntry(vocabId);
  }

  /// Replaces a misrecognized vocab entry with [correctedWord] (`P0-4` / `R16`).
  Future<bool> replaceVocabWord({
    required VocabEntry oldEntry,
    required String correctedWord,
    required LexiconDataSource lexicon,
    DateTime? now,
  }) async {
    final clean = correctedWord.trim();
    if (clean.isEmpty) return false;
    final lower = clean.toLowerCase();
    final lemma = (lexicon.lemmaOf(lower) ?? lower).toLowerCase();
    final lexEntry = lexicon.lookup(lemma) ?? lexicon.lookup(lower);
    await _vocabDao.deleteVocabEntry(oldEntry.id);
    return saveWordToVocab(
      lemma: lemma,
      surface: clean,
      sentence: oldEntry.sentence,
      bookId: oldEntry.bookId,
      paragraphId: oldEntry.paragraphId,
      dictSense: lexEntry?.fullZh ?? '',
      now: now,
    );
  }

  /// Splits a glued vocab entry into multiple independent entries (`P0-4` / `R16`).
  Future<int> splitVocabEntry({
    required VocabEntry oldEntry,
    required String spaceSeparatedWords,
    required LexiconDataSource lexicon,
    DateTime? now,
  }) async {
    final parts = spaceSeparatedWords
        .split(RegExp(r'[\s,;/]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (parts.length < 2) return 0;
    await _vocabDao.deleteVocabEntry(oldEntry.id);
    var savedCount = 0;
    for (final part in parts) {
      final lower = part.toLowerCase();
      final lemma = (lexicon.lemmaOf(lower) ?? lower).toLowerCase();
      final lexEntry = lexicon.lookup(lemma) ?? lexicon.lookup(lower);
      final ok = await saveWordToVocab(
        lemma: lemma,
        surface: part,
        sentence: oldEntry.sentence,
        bookId: oldEntry.bookId,
        paragraphId: oldEntry.paragraphId,
        dictSense: lexEntry?.fullZh ?? '',
        now: now,
      );
      if (ok) savedCount++;
    }
    return savedCount;
  }
}

final vocabServiceProvider = Provider<VocabService>((ref) {
  return VocabService(
    vocabDao: ref.watch(vocabDaoProvider),
    aiClient: ref.watch(aiClientProvider),
  );
});
