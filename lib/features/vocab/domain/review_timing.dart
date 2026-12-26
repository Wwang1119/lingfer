import '../../../core/db/app_database.dart';
import 'sm2.dart';

/// One scheduling decision shared by the preview and the database write.
class ReviewTiming {
  const ReviewTiming._(this.state, this.isEarly);

  factory ReviewTiming.compute(
    ReviewState? previous, {
    required int grade,
    required DateTime now,
  }) {
    final current = previous == null
        ? Sm2State.initial(now)
        : Sm2State(
            ease: previous.ease,
            intervalDays: previous.intervalDays,
            repetitions: previous.repetitions,
            dueAt: previous.dueAt,
            lastReviewedAt: previous.lastReviewedAt,
          );
    if (current.lastReviewedAt != null && current.dueAt.isAfter(now)) {
      return ReviewTiming._(current, true);
    }
    return ReviewTiming._(
      Sm2State.next(state: current, grade: grade, now: now),
      false,
    );
  }

  static const graduationIntervalDays = 21;
  final Sm2State state;
  final bool isEarly;
  bool get graduates =>
      !isEarly && state.intervalDays >= graduationIntervalDays;
}
