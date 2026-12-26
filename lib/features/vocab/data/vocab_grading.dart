part of 'vocab_service.dart';

/// Executed inside the fresh-card transaction in [VocabService.submitReviewGrade].
extension _VocabGrading on VocabService {
  Future<Sm2State> _grade({
    required VocabWithSource item,
    required int grade,
    required bool forceMastered,
    required DateTime timestamp,
  }) async {
    final timing = ReviewTiming.compute(
      item.reviewState,
      grade: grade,
      now: timestamp,
    );
    final nextSm2 = timing.state;
    if (timing.isEarly) {
      if (forceMastered && !item.isMastered) {
        await vocabDao.markWordKnown(
          item.entry.lemma,
          timestamp,
          surface: item.entry.surface,
          bookId: item.entry.bookId,
          bookTitle: item.displaySourceTitle,
        );
      }
      return nextSm2;
    }
    await vocabDao.upsertReviewState(
      ReviewStatesCompanion.insert(
        vocabId: item.entry.id,
        ease: nextSm2.ease,
        intervalDays: nextSm2.intervalDays,
        repetitions: nextSm2.repetitions,
        dueAt: nextSm2.dueAt,
        lastReviewedAt: Value<DateTime?>(nextSm2.lastReviewedAt),
      ),
    );

    final remembered = grade >= 3;
    final graduates = forceMastered || timing.graduates;
    await vocabDao.syncProfileLifecycle(
      lemma: item.entry.lemma,
      surface: item.entry.surface,
      legacyVocabId: item.entry.id,
      bookId: item.entry.bookId,
      bookTitle: item.displaySourceTitle,
      userState: graduates
          ? VocabProfileUserState.mastered
          : VocabProfileUserState.saved,
      lastAction: forceMastered
          ? VocabProfileAction.known
          : (graduates
                ? VocabProfileAction.autoMaster
                : VocabProfileAction.save),
      stateSource: forceMastered
          ? VocabStateSource.manual
          : (graduates
                ? VocabStateSource.algorithm
                : (item.profile?.stateSource ?? VocabStateSource.manual)),
      updatedAt: timestamp,
      reviewOutcome: remembered
          ? VocabReviewOutcome.remembered
          : VocabReviewOutcome.forgot,
      reviewedAt: timestamp,
      lapseDelta: remembered ? 0 : 1,
      resetLapses: graduates,
    );
    if (graduates) {
      await vocabDao.markWordKnown(
        item.entry.lemma,
        timestamp,
        source: forceMastered
            ? VocabStateSource.manual
            : VocabStateSource.algorithm,
        surface: item.entry.surface,
        bookId: item.entry.bookId,
        bookTitle: item.displaySourceTitle,
      );
    } else {
      await vocabDao.attachedDatabase.learningChanges?.wordChanged(
        item.entry.lemma,
        WordChange.review,
      );
    }
    return nextSm2;
  }
}
