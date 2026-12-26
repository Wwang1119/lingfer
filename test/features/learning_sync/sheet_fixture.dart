import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/features/learning_sync/data/learning_journal.dart';
import 'package:lingfer/features/learning_sync/domain/learning_controller.dart';
import 'package:lingfer/features/learning_sync/domain/sync_models.dart';
import 'package:lingfer/features/learning_sync/ui/learning_sheet.dart';

import '../../app/independent_profile.dart';
import 'learning_journal_test.dart' show save;
import 'sync_fixture.dart';

class SheetFixture {
  SheetFixture(this.tester, {this.platform = TargetPlatform.android});

  final WidgetTester tester;
  final TargetPlatform platform;
  final root = Directory.systemTemp.createTempSync('sheet-fixture-');
  final db = AppDatabase.inMemory();
  final second = independentProfile();
  final remote = SyncFixture();
  final other = SyncFixture();
  late final control = remote.controller(db, root, foreground: false);
  late final next = other.controller(
    second,
    root,
    session: 'other',
    foreground: false,
  );
  late final container = ProviderContainer(
    overrides: [learningControllerProvider.overrideWithValue(control)],
  );

  Future<void> open({
    SyncOptions? options = const SyncOptions(),
    Future<void> Function(LearningJournal)? seed,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = platform == TargetPlatform.android
        ? const Size(320, 588)
        : const Size(736, 316);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(() async {
      tester.view.reset();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      container.dispose();
      control.dispose();
      next.dispose();
      await db.close();
      await second.close();
      await root.delete(recursive: true);
    });
    if (options != null) {
      final journal = LearningJournal(db, sampleOwner);
      await remote.enable(null, options);
      await journal.configure(
        generation: sampleEpoch,
        session: remote.device,
        options: options,
      );
      await seed?.call(journal);
    }
    if (seed == null) await save(db);
    await control.refreshLocal();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: LingferAppTheme.buildMaterialTheme(
            LingferThemeKind.dark,
          ).copyWith(platform: platform),
          home: const Scaffold(body: SettingsLearningCard()),
        ),
      ),
    );
    await press(find.byKey(const Key('learning_sync_card')));
  }

  Future<void> switchSession() async {
    container.updateOverrides([
      learningControllerProvider.overrideWithValue(next),
    ]);
    await tester.pumpAndSettle();
  }

  Future<void> press(Finder target) async {
    await tester.pumpAndSettle();
    await Scrollable.ensureVisible(tester.element(target), alignment: .5);
    await tester.pumpAndSettle();
    expect(target.hitTestable(), findsOneWidget);
    await tester.tap(target);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }
}
