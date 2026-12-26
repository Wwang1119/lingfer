/// Only active, resettable evidence can add a hint. A past result stays
/// visible in review history even when the reader clears personalization.
bool needsPersonalHint({
  required int lookupDays14d,
  required int recentFirstAttemptLapses,
  required String lastReviewOutcome,
}) =>
    lookupDays14d >= 2 ||
    (recentFirstAttemptLapses > 0 && lastReviewOutcome != 'remembered');
