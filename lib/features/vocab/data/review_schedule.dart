import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/providers.dart';

final reviewClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// SQLite notifies about writes, but a card also becomes due when the clock
/// passes its scheduled instant. Wake only for the earliest outstanding card.
/// Re-read the clock on resume after sleep or a change of time zone.
final dueReviewCountStreamProvider = StreamProvider<int>((ref) {
  final clock = ref.watch(reviewClockProvider);
  final dao = ref.watch(vocabDaoProvider);
  final lifecycle = AppLifecycleListener(
    onResume: () {
      ref.invalidateSelf();
    },
  );
  Timer? timer;
  ref.onDispose(() {
    timer?.cancel();
    lifecycle.dispose();
  });
  return dao.watchReviewSchedule(clock()).map((schedule) {
    timer?.cancel();
    final next = schedule.next;
    if (next != null && ref.mounted) {
      final remaining = next.difference(clock());
      timer = Timer(remaining, () {
        if (ref.mounted) ref.invalidateSelf();
      });
    }
    return schedule.count;
  });
});
