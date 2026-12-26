part of 'vocab_service.dart';

/// Executed inside the fresh-card transaction in [VocabService.submitReviewGrade].
extension _VocabGrading on VocabService {
  Future<Sm2State> _grade({
    required VocabWithSource item,
    required int grade,
    required bool forceMastered,
    required DateTime timestamp,
  }) async {
    final prev = item.reviewState;
    // Early source practice or a change of time zone must not score a round twice.
    if (prev != null &&
        prev.lastReviewedAt != null &&
        prev.dueAt.isAfter(timestamp)) {
      if (forceMastered && !item.isMastered) {
        await vocabDao.markWordKnown(
          item.entry.lemma,
          timestamp,
          surface: item.entry.surface,
          bookId: item.entry.bookId,
          bookTitle: item.displaySourceTitle,
        );
      }
      return Sm2State(
        ease: prev.ease,
        intervalDays: prev.intervalDays,
        repetitions: prev.repetitions,
        dueAt: prev.dueAt,
        lastReviewedAt: prev.lastReviewedAt,
      );
    }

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
    final graduates =
        forceMastered ||
        nextSm2.intervalDays >= VocabService.graduationIntervalDays;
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
