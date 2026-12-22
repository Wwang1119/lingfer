import '../../../core/ai/ai_client.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/tables.dart';
import '../../../core/db/vocab_dao.dart';
import '../../lexicon/domain/gloss_selector.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../domain/review_quiz_engine.dart';
import 'vocab_service.dart';

enum LookupVocabSaveState {
  notSaved,
  sameContextSaved,
  canAddContext,
}

LookupVocabSaveState computeLookupVocabSaveState({
  required VocabWithSource? existing,
  required String bookId,
  required String paragraphId,
  required String sentence,
}) {
  if (existing == null) return LookupVocabSaveState.notSaved;
  if (hasMatchingSavedContext(
    existing: existing,
    bookId: bookId,
    paragraphId: paragraphId,
    sentence: sentence,
  )) {
    return existing.isMastered
        ? LookupVocabSaveState.notSaved
        : LookupVocabSaveState.sameContextSaved;
  }
  return LookupVocabSaveState.canAddContext;
}

Future<String> resolveSavedVocabSentence({
  required VocabDao vocabDao,
  required String rawSentence,
  required String paragraphId,
  required String surface,
  required String lemma,
}) async {
  var resolved = normalizeExtractedSentence(rawSentence);
  if (!hasUsableContextSentence(resolved) && paragraphId.trim().isNotEmpty) {
    final paraText = await vocabDao.getParagraphTextById(paragraphId);
    if (paraText != null && paraText.trim().isNotEmpty) {
      final span = locateTargetWordSpan(
        sentence: paraText,
        surface: surface,
        lemma: lemma,
      );
      resolved = extractSentenceAroundOffset(paraText, span?.$1 ?? 0);
    }
  }
  return resolved;
}

String normalizeVocabContextComparisonKey(String s) =>
    normalizeExtractedSentence(s).toLowerCase();

bool hasMatchingSavedContext({
  required VocabWithSource existing,
  required String bookId,
  required String paragraphId,
  required String sentence,
}) {
  final normTarget = normalizeVocabContextComparisonKey(sentence);
  for (final ctx in existing.contexts) {
    final normCtx = normalizeVocabContextComparisonKey(ctx.sentence);
    if (normTarget.isNotEmpty && normCtx == normTarget) return true;
    if (normTarget.isEmpty &&
        bookId.isNotEmpty &&
        paragraphId.isNotEmpty &&
        ctx.bookId == bookId &&
        ctx.paragraphId == paragraphId) {
      return true;
    }
  }
  final normEntry = normalizeVocabContextComparisonKey(existing.entry.sentence);
  if (normTarget.isNotEmpty && normEntry == normTarget) return true;
  return false;
}

bool checkIsSuspectMergedWord({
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

extension VocabRepairOps on VocabService {
  Future<int> repairEmptySentences() async {
    final all = await vocabDao.getAllVocabWithSource();
    var repaired = 0;
    for (final item in all) {
      final e = item.entry;
      if (hasUsableContextSentence(e.sentence) ||
          e.paragraphId.trim().isEmpty) {
        continue;
      }
      final paraText = await vocabDao.getParagraphTextById(e.paragraphId);
      if (paraText == null || paraText.trim().isEmpty) continue;
      final span = locateTargetWordSpan(
        sentence: paraText,
        surface: e.surface,
        lemma: e.lemma,
      );
      final extracted = extractSentenceAroundOffset(paraText, span?.$1 ?? 0);
      if (extracted.isNotEmpty && extracted != e.sentence) {
        await vocabDao.updateVocabSentence(vocabId: e.id, sentence: extracted);
        repaired++;
      }
    }
    return repaired;
  }

  Future<void> editContextAndWord({
    required VocabEntry entry,
    String? contextId,
    required String correctedWord,
    required String sentence,
    required String contextSense,
    required LexiconDataSource lexicon,
  }) async {
    final cleanWord = correctedWord.trim();
    final lower = cleanWord.toLowerCase();
    final nextLemma = cleanWord.isEmpty
        ? entry.lemma
        : (lexicon.lemmaOf(lower) ?? lower).toLowerCase();
    final lexEntry = lexicon.lookup(nextLemma) ?? lexicon.lookup(lower);
    final hasUserRevision = contextSense.trim().isNotEmpty;
    await vocabDao.updateVocabContextAndWord(
      vocabId: entry.id,
      contextId: contextId,
      nextLemma: nextLemma,
      nextDictSense: nextLemma != entry.lemma ? (lexEntry?.fullZh ?? '') : null,
      surface: cleanWord.isEmpty ? entry.surface : cleanWord,
      sentence: normalizeExtractedSentence(sentence),
      contextSense: contextSense.trim(),
      senseSource:
          hasUserRevision ? VocabSenseSource.user : VocabSenseSource.dictionary,
    );
  }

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
    await vocabDao.deleteVocabEntry(oldEntry.id);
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
    await vocabDao.deleteVocabEntry(oldEntry.id);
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

  /// Records an active user word tap in Reader (excluded from prefetch,
  /// onboarding, and settings previews per `L2`).
  Future<void> recordActiveWordLookup({
    required String lemma,
    String surface = '',
    String bookId = '',
    String bookTitle = '',
    DateTime? now,
  }) =>
      vocabDao.upsertActiveLookupProfile(
        lemma: lemma,
        surface: surface,
        bookId: bookId,
        bookTitle: bookTitle,
        now: now,
      );

  /// Undoes a manual `我认识` decision (`L2`: `「认识」可以撤销`).
  /// If the word was a saved vocab entry, transitions it back to `learning`;
  /// otherwise removes `known_words` so automatic level glosses return immediately.
  Future<void> undoMarkWordKnown(String lemma, {DateTime? now}) async {
    final norm = lemma.toLowerCase().trim();
    final existing = await vocabDao.getVocabByLemma(norm);
    if (existing != null && existing.status == VocabStatus.mastered) {
      await relearnVocabEntry(existing, now: now);
    } else {
      await vocabDao.unmarkWordKnown(norm, now: now);
    }
  }

  /// Clears personalized lookup-day and first-attempt lapse counters while
  /// preserving saved vocab, contexts, SM-2 review states, and `known_words` (`L2`).
  Future<int> resetPersonalizationStats() =>
      vocabDao.resetPersonalizationProfileStats();
}

Future<String?> performBackfillContextSense({
  required VocabDao vocabDao,
  required AiClient aiClient,
  required VocabEntry entry,
  VocabContext? targetContext,
  bool allowOnlineAi = true,
}) async {
  final activeSense =
      targetContext != null ? targetContext.contextSense : entry.contextSense;
  final activeSource =
      targetContext != null ? targetContext.senseSource : entry.senseSource;
  if (activeSource == VocabSenseSource.user || activeSense.trim().isNotEmpty) {
    return activeSense.trim().isNotEmpty ? activeSense : null;
  }
  final sentence =
      targetContext != null ? targetContext.sentence : entry.sentence;
  final surface =
      targetContext != null ? targetContext.surface : entry.surface;
  if (!allowOnlineAi ||
      sentence.trim().isEmpty ||
      !(await aiClient.hasActiveEndpoint())) {
    return null;
  }
  try {
    final res = await aiClient.sense(
      word: surface.isNotEmpty ? surface : entry.lemma,
      sentence: sentence,
    );
    if (res.senseZh.isNotEmpty) {
      if (targetContext != null) {
        await vocabDao.updateSingleContextSense(
          vocabId: entry.id,
          contextId: targetContext.id,
          contextSense: res.senseZh,
          senseSource: VocabSenseSource.ai,
        );
      } else {
        await vocabDao.updateContextSense(
          vocabId: entry.id,
          contextSense: res.senseZh,
          senseSource: VocabSenseSource.ai,
        );
      }
      return res.senseZh;
    }
  } catch (_) {}
  return null;
}
