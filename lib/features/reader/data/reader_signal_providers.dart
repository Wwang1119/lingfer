import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/providers.dart';
import '../../../core/db/vocab_dao.dart';
import '../../lexicon/data/lexicon_repository.dart';
import '../../lexicon/domain/adaptive_gloss_planner.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../../settings/data/reading_prefs.dart';
import '../../vocab/data/review_schedule.dart';
import '../../vocab/domain/sm2.dart';
import '../domain/reading_signals.dart';

final readerKnownLemmasProvider = StreamProvider.autoDispose<Set<String>>(
  (ref) => ref.watch(vocabDaoProvider).watchKnownLemmas().distinct(setEquals),
);

final readerVocabLemmasProvider = StreamProvider.autoDispose<Set<String>>(
  (ref) => ref.watch(vocabDaoProvider).watchVocabLemmas().distinct(setEquals),
);

/// Expiration is a local calendar event. It also happens when no table is
/// touched, or the device sleeps through the 04:00 boundary.
final readerStudyDayProvider = Provider.autoDispose<DateTime>((ref) {
  final clock = ref.watch(reviewClockProvider);
  final now = clock();
  final day = Sm2State.logicalDayAnchor(now);
  final next = DateTime(
    day.year,
    day.month,
    day.day + 1,
    Sm2State.rolloverHourLocal,
  );
  void refresh() {
    if (ref.mounted) ref.invalidateSelf();
  }

  final timer = Timer(next.difference(now), refresh);
  final lifecycle = AppLifecycleListener(onResume: refresh);
  ref.onDispose(() {
    timer.cancel();
    lifecycle.dispose();
  });
  return day;
});

final _mutationTickProvider = StreamProvider.autoDispose<int>(
  (ref) => ref.watch(vocabDaoProvider).watchAdaptiveProfileMutationTick(),
);

typedef SignalRevision = ({DateTime day, int tick});

final readerSignalRevisionProvider = Provider.autoDispose<SignalRevision>((
  ref,
) {
  return (
    day: ref.watch(readerStudyDayProvider),
    tick: ref.watch(_mutationTickProvider).value ?? 0,
  );
});

typedef ReaderSignalInputs = ({
  SignalRevision revision,
  LexiconDataSource? lexicon,
  DateTime Function() clock,
});

final readerSignalInputsProvider = Provider.autoDispose<ReaderSignalInputs?>((
  ref,
) {
  final enabled = ref.watch(
    readingPrefsProvider.select(
      (prefs) => prefs.adaptiveGlossEnabled && prefs.readingLanguage.isEnglish,
    ),
  );
  if (!enabled) return null;
  return (
    revision: ref.watch(readerSignalRevisionProvider),
    lexicon: ref.watch(lexiconDataSourceProvider).value,
    clock: ref.watch(reviewClockProvider),
  );
});

ReadingSignalOptions? signalOptions(ReaderSignalInputs? inputs) =>
    inputs == null ? null : (now: inputs.clock(), lexicon: inputs.lexicon);

/// An excerpt is read-only. Looking at one must not increment a lookup or
/// scan every word in the profile.
final previewSignalsProvider = FutureProvider.autoDispose
    .family<Map<String, AdaptiveWordSignal>, String>((ref, text) async {
      final options = signalOptions(ref.watch(readerSignalInputsProvider));
      if (options == null || options.lexicon == null) return const {};
      final signals = ReadingSignals(
        ref.watch(vocabDaoProvider),
        source: () => options,
      );
      ref.onDispose(signals.dispose);
      await signals.replace([text]);
      return signals.value;
    });
