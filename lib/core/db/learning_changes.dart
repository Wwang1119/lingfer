/// Optional per-account persistence. The caller holds the same Drift transaction
/// as the user-visible mutation. These callbacks must never start a network call.
enum WordChange { save, manual, review, observe, reset }

abstract interface class LearningChanges {
  Future<void> beforeOpen();
  Future<void> wordChanged(String lemma, WordChange change);
  Future<void> examplesChanged(String vocabId);
  Future<void> positionChanged(String bookId);
}
