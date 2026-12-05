import 'dart:math' as math;

/// Immutable SM-2 spaced repetition state (`T3.4`).
class Sm2State {
  const Sm2State({
    required this.ease,
    required this.intervalDays,
    required this.repetitions,
    required this.dueAt,
    this.lastReviewedAt,
  });

  factory Sm2State.initial(DateTime now) {
    return Sm2State(
      ease: initialEase,
      intervalDays: 0,
      repetitions: 0,
      dueAt: logicalDayAnchor(now),
    );
  }

  static const double initialEase = 2.5;
  static const double minEase = 1.3;
  static const int rolloverHourLocal = 4;

  final double ease;
  final int intervalDays;
  final int repetitions;
  final DateTime dueAt;
  final DateTime? lastReviewedAt;

  /// Computes the 04:00 local-time day boundary (`T3.4` rule 3:
  /// "换日统一按用户当地时间凌晨 4 点计算").
  static DateTime logicalDayAnchor(DateTime now) {
    final local = now.toLocal();
    final baseDate = local.hour < rolloverHourLocal
        ? DateTime(local.year, local.month, local.day - 1, rolloverHourLocal)
        : DateTime(local.year, local.month, local.day, rolloverHourLocal);
    return baseDate;
  }

  /// Pure standard SM-2 transition (`grade` in `{1, 3, 4, 5}`).
  static Sm2State next({
    required Sm2State state,
    required int grade,
    required DateTime now,
  }) {
    final clampedGrade = grade.clamp(0, 5);
    final diff = 5 - clampedGrade;
    final updatedEase = math.max(
      minEase,
      state.ease + (0.1 - diff * (0.08 + diff * 0.02)),
    );

    final int nextReps;
    final int nextInterval;

    if (clampedGrade < 3) {
      nextReps = 0;
      nextInterval = 1;
    } else {
      nextReps = state.repetitions + 1;
      if (state.repetitions == 0) {
        nextInterval = 1;
      } else if (state.repetitions == 1) {
        nextInterval = 6;
      } else {
        nextInterval = math.max(1, (state.intervalDays * updatedEase).round());
      }
    }

    final todayAnchor = logicalDayAnchor(now);
    final nextDue = DateTime(
      todayAnchor.year,
      todayAnchor.month,
      todayAnchor.day + nextInterval,
      rolloverHourLocal,
    );

    return Sm2State(
      ease: updatedEase,
      intervalDays: nextInterval,
      repetitions: nextReps,
      dueAt: nextDue,
      lastReviewedAt: now,
    );
  }
}

/// Replaces occurrences of [surface] (or [lemma]) inside [sentence] with `______`.
String buildClozeSentence({
  required String sentence,
  required String surface,
  required String lemma,
}) {
  if (sentence.isEmpty) {
    return '______';
  }
  if (surface.isNotEmpty) {
    final surfaceRe = RegExp(
      '\\b${RegExp.escape(surface)}\\b',
      caseSensitive: false,
    );
    if (surfaceRe.hasMatch(sentence)) {
      return sentence.replaceFirst(surfaceRe, '______');
    }
  }
  if (lemma.isNotEmpty) {
    final lemmaRe = RegExp(
      '\\b${RegExp.escape(lemma)}[a-z]*\\b',
      caseSensitive: false,
    );
    if (lemmaRe.hasMatch(sentence)) {
      return sentence.replaceFirst(lemmaRe, '______');
    }
  }
  return sentence;
}
