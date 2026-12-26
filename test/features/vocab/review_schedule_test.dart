import 'package:drift/drift.dart' show Value;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/features/vocab/data/review_schedule.dart';
import '../learning_sync/learning_journal_test.dart' show save, vocabulary;

void main() {
  final anchor = DateTime(2026, 12, 26, 4);
  late AppDatabase db;
  setUp(() async {
    db = AppDatabase.inMemory();
    await save(db);
    await db
        .update(db.reviewStates)
        .write(ReviewStatesCompanion(dueAt: Value(anchor)));
  });
  tearDown(() async {
    await db.close();
  });

  test(
    'the badge aggregates the next deadline for learning cards only',
    () async {
      final dao = db.vocabDao;
      final before = anchor.subtract(const Duration(seconds: 1));
      expect(await dao.watchReviewSchedule(before).first, (
        count: 0,
        next: anchor,
      ));
      expect(await dao.watchReviewSchedule(anchor).first, (
        count: 1,
        next: null,
      ));
      await vocabulary(db).markWordKnownOrMastered('bank');
      expect(await dao.watchReviewSchedule(before).first, (
        count: 0,
        next: null,
      ));
      expect(await dao.watchReviewSchedule(anchor).first, (
        count: 0,
        next: null,
      ));
    },
  );

  testWidgets(
    'foreground rollover, time changes during sleep and teardown require no writes',
    (tester) async {
      var now = anchor.subtract(const Duration(seconds: 1));
      final scope = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          reviewClockProvider.overrideWithValue(() => now),
        ],
      );
      final listener = scope.listen(dueReviewCountStreamProvider, (_, _) {});
      Future<void> expectCount(int wanted) async {
        for (var i = 0; i < 12; i++) {
          await tester.pump();
          if (listener.read().asData?.value == wanted) break;
          await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        }
        expect(listener.read().requireValue, wanted);
      }

      try {
        await expectCount(0);
        now = anchor;
        await tester.pump(const Duration(seconds: 1));
        await expectCount(1);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        now = anchor.subtract(const Duration(hours: 2));
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await expectCount(0);
      } finally {
        listener.close();
        scope.dispose();
        await tester.pump();
      }
    },
  );
}
