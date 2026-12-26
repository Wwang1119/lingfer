import '../../../core/ai/ai_client.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/tables.dart';
import '../../../core/db/vocab_dao.dart';
import '../../lexicon/domain/gloss_selector.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../domain/review_quiz_engine.dart';
import 'vocab_service.dart';

enum LookupVocabSaveState { notSaved, sameContextSaved, canAddContext }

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
    return LookupVocabSaveState.sameContextSaved;
  }
  return LookupVocabSaveState.canAddContext;
}

Future<String> resolveSavedVocabSentence({
  required VocabDao vocabDao,
  required String rawSentence,
  required String bookId,
  required String paragraphId,
  required String surface,
  required String lemma,
}) async {
  var resolved = normalizeExtractedSentence(rawSentence);
  if (resolved.isEmpty &&
      bookId.trim().isNotEmpty &&
      paragraphId.trim().isNotEmpty) {
    final paraText = await vocabDao.getParagraphTextById(
      paragraphId,
      bookId: bookId,
    );
    if (paraText != null && paraText.trim().isNotEmpty) {
      final span = locateTargetWordSpan(
        sentence: paraText,
        surface: surface,
        lemma: lemma,
      );
      if (span != null) {
        resolved = extractSentenceAroundOffset(paraText, span.$1);
      }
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
  bool sameSource(String id, String paragraph) =>
      bookId.trim() == id.trim() && paragraphId.trim() == paragraph.trim();
  for (final ctx in existing.contexts) {
    if (!sameSource(ctx.bookId, ctx.paragraphId)) continue;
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
  if (normTarget.isNotEmpty &&
      normEntry == normTarget &&
      sameSource(existing.entry.bookId, existing.entry.paragraphId)) {
    return true;
  }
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
  Future<int> repairEmptySentences({List<VocabWithSource>? batch}) async {
    final entries = batch == null
        ? vocabDao.emptySentenceCandidates()
        : Stream.fromIterable(batch.map((item) => item.entry));
    var repaired = 0;
    await for (final e in entries) {
      if (e.sentence.trim().isNotEmpty ||
          e.paragraphId.isEmpty ||
          e.bookId.isEmpty) {
        continue;
      }
      final changed = await vocabDao.transaction(() async {
        final current = await vocabDao.getVocabWithSourceById(e.id);
        if (current == null || current.entry != e) return false;
        final primary = current.primaryContext;
        if (primary != null &&
            (primary.sentence.trim().isNotEmpty ||
                primary.paragraphId != e.paragraphId ||
                primary.bookId != e.bookId)) {
          return false;
        }
        final extracted = await resolveSavedVocabSentence(
          vocabDao: vocabDao,
          rawSentence: '',
          bookId: e.bookId,
          paragraphId: e.paragraphId,
          surface: e.surface,
          lemma: e.lemma,
        );
        if (extracted.isEmpty) return false;
        await vocabDao.updateVocabSentence(vocabId: e.id, sentence: extracted);
        return true;
      });
      if (changed) repaired++;
    }
    return repaired;
  }

  Future<void> editContextAndWord({
    required VocabEntry entry,
    String? contextId,
    VocabContext? expectedContext,
    required String correctedWord,
    required String sentence,
    required String contextSense,
    required LexiconDataSource lexicon,
  }) async {
    final cleanWord = correctedWord.trim();
    final lower = cleanWord.toLowerCase();
    final priorSurface = expectedContext?.surface ?? entry.surface;
    final nextLemma =
        cleanWord.isEmpty || lower == priorSurface.trim().toLowerCase()
        ? entry.lemma
        : (lexicon.lemmaOf(lower) ?? lower).toLowerCase();
    final lexEntry = lexicon.lookup(nextLemma) ?? lexicon.lookup(lower);
    final oldSense = expectedContext?.contextSense ?? entry.contextSense;
    final keptSense = oldSense.trim() == contextSense.trim();
    await vocabDao.updateVocabContextAndWord(
      vocabId: entry.id,
      contextId: contextId,
      expectedEntry: entry,
      expectedContext: expectedContext,
      nextLemma: nextLemma,
      nextDictSense: nextLemma != entry.lemma ? (lexEntry?.fullZh ?? '') : null,
      surface: cleanWord.isEmpty ? priorSurface : cleanWord,
      sentence: normalizeExtractedSentence(sentence),
      contextSense: contextSense.trim(),
      senseSource: keptSense
          ? (expectedContext?.senseSource ?? entry.senseSource)
          : contextSense.trim().isNotEmpty
          ? VocabSenseSource.user
          : VocabSenseSource.dictionary,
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
    final current = await vocabDao.getVocabWithSourceById(oldEntry.id);
    if (current == null || current.entry.lemma != oldEntry.lemma) return false;
    await vocabDao.updateVocabContextAndWord(
      vocabId: oldEntry.id,
      contextId: current.primaryContext?.id,
      expectedEntry: oldEntry,
      expectedContext: current.primaryContext,
      nextLemma: lemma,
      nextDictSense: lexEntry?.fullZh ?? '',
      surface: clean,
      sentence: current.entry.sentence,
      contextSense: current.entry.contextSense,
      senseSource: current.entry.senseSource,
    );
    return true;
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
    return vocabDao.transaction(() async {
      final original = await vocabDao.getVocabWithSourceById(oldEntry.id);
      if (original == null || original.entry != oldEntry) return 0;
      final used = <String>{};
      final known = await vocabDao.getKnownLemmas();
      for (final part in parts) {
        final lower = part.toLowerCase();
        final lemma = (lexicon.lemmaOf(lower) ?? lower).toLowerCase();
        if (!used.add(lemma) ||
            await vocabDao.getVocabByLemma(lemma) != null ||
            known.contains(lemma)) {
          throw const VocabEditConflict();
        }
        final lexEntry = lexicon.lookup(lemma) ?? lexicon.lookup(lower);
        if (!await saveWordToVocab(
          lemma: lemma,
          surface: part,
          sentence: original.entry.sentence,
          bookId: original.entry.bookId,
          paragraphId: original.entry.paragraphId,
          dictSense: lexEntry?.fullZh ?? '',
          now: now,
        )) {
          throw const VocabEditConflict();
        }
        for (final ctx in original.contexts.where((c) => !c.isPrimary)) {
          await saveWordToVocab(
            lemma: lemma,
            surface: part,
            sentence: ctx.sentence,
            bookId: ctx.bookId,
            paragraphId: ctx.paragraphId,
            dictSense: lexEntry?.fullZh ?? '',
            allowAdditionalContext: true,
            now: now,
          );
        }
      }
      await vocabDao.deleteVocabEntry(oldEntry.id);
      return used.length;
    });
  }

  /// Records an active user word tap in Reader (excluded from prefetch,
  /// onboarding, and settings previews per `L2`).
  Future<void> recordActiveWordLookup({
    required String lemma,
    String surface = '',
    String bookId = '',
    String bookTitle = '',
    DateTime? now,
  }) => vocabDao.upsertActiveLookupProfile(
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

  /// Account profiles record opted-in changes for the sync journal.
  bool get supportsLearningSync =>
      vocabDao.attachedDatabase.learningChanges != null;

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
  final activeSense = targetContext != null
      ? targetContext.contextSense
      : entry.contextSense;
  final activeSource = targetContext != null
      ? targetContext.senseSource
      : entry.senseSource;
  if (activeSource == VocabSenseSource.user || activeSense.trim().isNotEmpty) {
    return activeSense.trim().isNotEmpty ? activeSense : null;
  }
  final sentence = targetContext != null
      ? targetContext.sentence
      : entry.sentence;
  final surface = targetContext != null ? targetContext.surface : entry.surface;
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
      return await vocabDao.transaction(() async {
        final fresh = await vocabDao.getVocabWithSourceById(entry.id);
        if (fresh == null || fresh.entry.lemma != entry.lemma) return null;
        final latest = targetContext == null
            ? fresh.primaryContext
            : fresh.contexts.where((c) => c.id == targetContext.id).firstOrNull;
        if (targetContext != null && latest == null) return null;
        if ((latest?.sentence ?? fresh.entry.sentence) != sentence ||
            (latest?.surface ?? fresh.entry.surface) != surface) {
          return null;
        }
        final stored = latest?.contextSense ?? fresh.entry.contextSense;
        if (stored.trim().isNotEmpty) return stored;
        if ((latest?.senseSource ?? fresh.entry.senseSource) ==
            VocabSenseSource.user) {
          return null;
        }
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
      });
    }
  } catch (_) {}
  return null;
}
