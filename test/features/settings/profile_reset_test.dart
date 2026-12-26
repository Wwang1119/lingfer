import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/vocab_dao.dart';
import 'package:lingfer/features/settings/data/reading_prefs.dart';
import 'package:lingfer/features/settings/ui/settings_vocab_profile_card.dart';
import 'package:lingfer/features/vocab/data/vocab_service.dart';

import '../../app/independent_profile.dart';
import '../learning_sync/learning_journal_test.dart' show vocabulary, date;

Future<AppDatabase> _database({bool second = false}) async {
  final db = second ? independentProfile() : AppDatabase.inMemory();
  addTearDown(db.close);
  await db.vocabDao.upsertActiveLookupProfile(lemma: 'bank', now: date);
  return db;
}

Future<ProviderContainer> _open(
  WidgetTester tester,
  AppDatabase db,
  TargetPlatform platform,
) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = platform == TargetPlatform.iOS
      ? const Size(740, 320)
      : const Size(320, 640);
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  final container = ProviderContainer(
    overrides: [vocabServiceProvider.overrideWithValue(vocabulary(db))],
  );
  addTearDown(() {
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    tester.view.reset();
    container.dispose();
  });
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: LingferAppTheme.buildMaterialTheme(
          LingferThemeKind.dark,
        ).copyWith(platform: platform),
        home: const Scaffold(
          body: SingleChildScrollView(
            child: SettingsVocabProfileCard(prefs: ReadingPrefs()),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

Future<void> _press(
  WidgetTester tester,
  String id, {
  bool twice = false,
}) async {
  final target = find.byKey(Key(id));
  await Scrollable.ensureVisible(tester.element(target), alignment: .5);
  await tester.pumpAndSettle();
  expect(target.hitTestable(), findsOneWidget);
  expect(tester.getSize(target).height, greaterThanOrEqualTo(48));
  await tester.tap(target);
  // The route barrier may already cover the target before the next frame.
  if (twice) await tester.tap(target, warnIfMissed: false);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

Future<String> _days(AppDatabase db) async =>
    (await db.vocabDao.getVocabProfile('bank'))!.recentLookupDays;

void main() {
  const reset = 'settings_reset_personal_stats_row';
  const confirm = 'confirm_reset_personal_stats_button';
  const cancel = 'cancel_reset_personal_stats_button';

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('$platform cancellation, failed reset and retry at 200%', (
      tester,
    ) async {
      final db = await _database();
      await _open(tester, db, platform);
      final before = await _days(db);
      expect(before, isNotEmpty);
      await _press(tester, reset, twice: true);
      expect(find.byType(ResetPersonalStatsConfirmSheet), findsOneWidget);
      expect(find.textContaining('完整保留'), findsOneWidget);
      expect(find.textContaining('其他设备'), findsNothing);
      await _press(tester, cancel);
      expect(await _days(db), before);
      await db.customStatement("""
        CREATE TRIGGER reject_reset BEFORE UPDATE ON vocab_profiles
        BEGIN SELECT RAISE(ABORT,'database fixture'); END
      """);
      await _press(tester, reset);
      await _press(tester, confirm, twice: true);
      expect(
        find.text(LingferProfileStrings.resetPersonalStatsFailure),
        findsOneWidget,
      );
      expect(find.textContaining('database fixture'), findsNothing);
      expect(await _days(db), before);
      await db.customStatement('DROP TRIGGER reject_reset');
      await _press(tester, reset);
      await _press(tester, confirm);
      expect(await _days(db), isEmpty);
      expect(
        find.text(LingferProfileStrings.resetPersonalStatsDoneToast),
        findsOneWidget,
      );
      expect(
        find.text(LingferProfileStrings.resetPersonalStatsFailure),
        findsNothing,
      );
    });
  }

  testWidgets('switching profiles dismisses the previous reset authority', (
    tester,
  ) async {
    final a = await _database();
    final b = await _database(second: true);
    final container = await _open(tester, a, TargetPlatform.android);
    await _press(tester, reset);
    container.updateOverrides([
      vocabServiceProvider.overrideWithValue(vocabulary(b)),
    ]);
    await tester.pumpAndSettle();
    await _press(tester, confirm);
    expect(await _days(a), isNotEmpty);
    expect(await _days(b), isNotEmpty);
    expect(
      find.text(LingferProfileStrings.resetPersonalStatsScopeChanged),
      findsOneWidget,
    );
    await _press(tester, reset);
    await _press(tester, confirm);
    expect(await _days(a), isNotEmpty);
    expect(await _days(b), isEmpty);
    container.updateOverrides([
      vocabServiceProvider.overrideWithValue(vocabulary(a)),
    ]);
    await tester.pumpAndSettle();
    expect(
      find.text(LingferProfileStrings.resetPersonalStatsDoneToast),
      findsNothing,
    );
  });
}
