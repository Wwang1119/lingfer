part of 'vocab_service.dart';

/// Only the selected lemma and its examples are needed by a word card.
/// Profile counters and lookup history do not determine write eligibility.
class LookupMemory {
  const LookupMemory({
    required this.lemma,
    required this.stored,
    required this.known,
  });
  final String lemma;
  final VocabWithSource? stored;
  final KnownWord? known;

  bool get isKnown => known != null || stored?.isMastered == true;

  bool matches(LookupMemory latest) =>
      latest.lemma == lemma &&
      latest.known == known &&
      latest.stored?.entry == stored?.entry &&
      latest.stored?.reviewState == stored?.reviewState &&
      listEquals(latest.stored?.contexts, stored?.contexts);
}

extension VocabLookupOps on VocabService {
  Future<LookupMemory> _memory(String lemma) async {
    final normalized = lemma.toLowerCase().trim();
    if (normalized.isEmpty) throw ArgumentError('A word is required');
    return LookupMemory(
      lemma: normalized,
      stored: await vocabDao.getVocabWithSourceByLemma(normalized),
      known: await vocabDao.knownWord(normalized),
    );
  }

  Future<LookupMemory> lookupMemory(String lemma) =>
      vocabDao.transaction(() => _memory(lemma));

  /// Recording a lookup is best effort. Offline definitions remain useful if
  /// the history table, personalization settings or writes are unavailable.
  Future<({LookupMemory? memory, VocabProfile? profile, bool historySaved})>
  openWord({
    required String lemma,
    required String surface,
    required String bookId,
  }) async {
    var historySaved = true;
    VocabProfile? profile;
    try {
      await recordActiveWordLookup(
        lemma: lemma,
        surface: surface,
        bookId: bookId,
      );
    } catch (_) {
      historySaved = false;
    }
    try {
      profile = await vocabDao.getVocabProfile(lemma);
    } catch (_) {
      // The optional archive explanation can be omitted.
    }
    LookupMemory? memory;
    try {
      memory = await lookupMemory(lemma);
    } catch (_) {
      // The word card offers an independent retry before accepting changes.
    }
    return (memory: memory, profile: profile, historySaved: historySaved);
  }

  /// A newly synced example, mastery decision or grade must not be silently
  /// undone by an already open word card or by a delayed Undo action.
  Future<({LookupMemory after, T result})> writeLookup<T>({
    required String lemma,
    required LookupMemory? expected,
    required Future<T> Function() write,
  }) => vocabDao.transaction(() async {
    if (expected != null && !expected.matches(await _memory(lemma))) {
      throw const ReviewSnapshotChanged();
    }
    final result = await write();
    return (after: await _memory(lemma), result: result);
  });
}
