import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/features/learning_sync/data/learning_journal.dart';
import 'package:lingfer/features/learning_sync/data/learning_profiles.dart';
import 'package:lingfer/features/learning_sync/domain/learning_controller.dart';
import 'package:lingfer/features/learning_sync/domain/sync_models.dart';
import 'package:lingfer/features/learning_sync/ui/learning_sheet.dart';

import 'learning_journal_test.dart' show save;
import 'sync_fixture.dart';

void main() {
  late AppDatabase db;
  late Directory temp;
  late SyncFixture remote;
  late LearningJournal log;
  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = AppDatabase.inMemory();
    temp = Directory.systemTemp.createTempSync('learning_controller_');
    remote = SyncFixture();
  });
  tearDown(() async {
    await db.close();
    await temp.delete(recursive: true);
  });
  Future<LearningController> setup({String? session}) async {
    log = LearningJournal(db, sampleOwner);
    await remote.enable(null, const SyncOptions());
    await log.configure(
      generation: sampleEpoch,
      session: remote.device,
      options: const SyncOptions(),
    );
    await save(db);
    final ctrl = remote.controller(db, temp, session: session);
    addTearDown(ctrl.dispose);
    await ctrl.refreshLocal();
    return ctrl;
  }

  test(
    'fresh login alone never copies a guest profile, preview has counts, activation is explicit',
    () async {
      await save(db);
      String? activated;
      final ctrl = remote.controller(
        db,
        temp,
        activate: (value) async => activated = value,
      );
      addTearDown(ctrl.dispose);
      expect(remote.requests, 0);
      expect(ctrl.active, isFalse);
      final plan = await ctrl.preview();
      expect(plan.counts.words, 1);
      expect(plan.newProfile, isTrue);
      expect(remote.enabled, isFalse);
      expect(activated, isNull);
      await ctrl.enable(
        plan,
        const SyncOptions(),
        copyGuest: false,
        confirmReset: false,
      );
      expect(activated, sampleOwner);
      final fresh = LearningProfiles(temp).open(sampleOwner);
      addTearDown(fresh.close);
      expect(await fresh.booksDao.getAllBooks(), isEmpty);
      expect(await fresh.vocabDao.getVocabByLemma('bank'), isNull);
      expect(await db.vocabDao.getVocabByLemma('bank'), isNotNull);
    },
  );

  test(
    'pause cancels a late acknowledgment and leaves a stable, exportable operation',
    () async {
      final ctrl = await setup();
      remote.waiting = Completer<void>();
      final sync = ctrl.sync();
      await remote.sent.future;
      await ctrl.pause();
      expect(remote.disabled, 1);
      expect(remote.closed, isTrue);
      remote.waiting!.complete();
      await sync;
      final summary = await log.summary();
      expect(summary.pending, 1);
      expect(summary.enabled, isFalse);
      expect(summary.lastSuccess, isNull);
      final file = await log.exportRecords();
      final report = jsonDecode(file) as SyncMap;
      expect(file, isNot(contains(remote.device)));
      expect(file, isNot(contains('original')));
      expect(report['vocabulary'], hasLength(1));
      expect(report['examples'], hasLength(1));
      expect((report['unsent'] as SyncMap)['operations'], hasLength(1));
    },
  );

  test(
    'foreground retry continues once, account change cancels in-flight callbacks',
    () async {
      final ctrl = await setup();
      remote.online = false;
      await ctrl.sync();
      expect(ctrl.issue?.code, 'offline');
      expect((await log.summary()).lastSuccess, isNull);
      remote.online = true;
      remote.waiting = Completer<void>();
      final job = ctrl.sync();
      await remote.sent.future;
      ctrl.foreground(false);
      remote.waiting!.complete();
      await job;
      expect((await log.summary()).pending, 1);
      expect(ctrl.busy, isFalse);
      ctrl.foreground(true);
      await ctrl.sync();
      expect((await log.summary()).pending, 0);
      expect((await log.summary()).lastSuccess, isNotNull);
    },
  );

  test(
    'an old local grant is not reusable after login in a different session',
    () async {
      final ctrl = await setup(session: 'new-login');
      expect(ctrl.active, isFalse);
      await ctrl.sync();
      expect(remote.pushes, 0);
      expect(ctrl.issue?.code, 'unauthorized');
      expect((await log.summary()).pending, 1);
      final status = await ctrl.preview();
      await ctrl.enable(
        status,
        const SyncOptions(),
        copyGuest: false,
        confirmReset: false,
      );
      expect(remote.pushes, 1);
      expect(ctrl.active, isTrue);
    },
  );

  test(
    'unconfirmed local creation revokes the grant and keeps guest data',
    () async {
      await save(db);
      final ctrl = remote.controller(
        db,
        temp,
        activate: (_) async => throw SyncFailure.stopped,
      );
      addTearDown(ctrl.dispose);
      final plan = await ctrl.preview();
      await expectLater(
        ctrl.enable(
          plan,
          const SyncOptions(),
          copyGuest: true,
          confirmReset: false,
        ),
        throwsA(isA<SyncFailure>()),
      );
      expect(remote.enabled, isFalse);
      expect(remote.pushes, 0);
      expect(await db.vocabDao.getVocabByLemma('bank'), isNotNull);
    },
  );

  test(
    'offline revocation survives restart without sending a single word',
    () async {
      final ctrl = await setup();
      remote.online = false;
      await ctrl.pause();
      expect(ctrl.active, isFalse);
      expect(ctrl.issue?.code, 'revocation_pending');
      expect(await log.needsRevocation('unrelated-session'), isFalse);
      final restarted = remote.controller(db, temp);
      addTearDown(restarted.dispose);
      await restarted.refreshLocal();
      expect(restarted.issue?.code, 'revocation_pending');
      remote.online = true;
      await restarted.pause();
      expect(remote.enabled, isFalse);
      expect(restarted.issue, isNull);
      expect(await log.needsRevocation(remote.device), isFalse);
      expect(remote.pushes, 0);
      expect((await log.summary()).pending, 1);
    },
  );

  test(
    'preview and background polls cannot reuse a replaced cloud copy',
    () async {
      final ctrl = await setup();
      await remote.erase(sampleEpoch);
      final preview = await ctrl.preview();
      expect(preview.reset, isTrue);
      expect(ctrl.issue, SyncFailure.changed);
      expect(ctrl.active, isFalse);
      expect((await log.summary()).pending, 1);
      await expectLater(
        ctrl.enable(
          preview,
          const SyncOptions(),
          copyGuest: false,
          confirmReset: false,
        ),
        throwsA(SyncFailure.changed),
      );
      expect(remote.enabled, isFalse);
      await ctrl.sync();
      expect(remote.pushes, 0);
      await ctrl.enable(
        preview,
        const SyncOptions(),
        copyGuest: false,
        confirmReset: true,
      );
      expect(ctrl.issue, isNull);
      expect(ctrl.active, isTrue);
      expect((await log.summary()).generation, 'f' * 32);
      expect(remote.pushes, 1);
    },
  );

  testWidgets(
    'repeated writes bring forward a pending poll without starving it',
    (tester) async {
      final ctrl = await setup();
      await ctrl.sync();
      await tester.pump();
      expect(remote.pushes, 1);
      await save(db, lemma: 'river');
      for (var i = 0; i < 14; i++) {
        await tester.pump(const Duration(milliseconds: 700));
        await db.customStatement('SELECT 1');
        db.markTablesUpdated({db.books});
      }
      await tester.pump();
      expect(remote.pushes, 2);
      ctrl.foreground(false);
      await tester.pump(const Duration(seconds: 3));
    },
  );

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('consent stays optional on $platform at 320px and 1.4x', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await save(db);
      final ctrl = remote.controller(db, temp);
      addTearDown(ctrl.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [learningControllerProvider.overrideWithValue(ctrl)],
          child: MaterialApp(
            theme: LingferAppTheme.buildMaterialTheme(
              LingferThemeKind.light,
            ).copyWith(platform: platform),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.4)),
              child: child!,
            ),
            home: const Scaffold(body: SettingsLearningCard()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('仅在本机'), findsOneWidget);
      await tester.tap(find.byKey(const Key('learning_sync_card')));
      await tester.pumpAndSettle();
      expect(remote.requests, 0);
      final choose = find.byKey(const Key('learning_choose'));
      await tester.ensureVisible(choose);
      await tester.tap(choose);
      await tester.pumpAndSettle();
      expect(find.textContaining('1 个词'), findsOneWidget);
      for (final key in [
        'learning_copy',
        'learning_examples',
        'learning_positions',
      ]) {
        expect(tester.widget<Switch>(find.byKey(Key(key))).value, isFalse);
      }
      expect(remote.enabled, isFalse);
      expect(remote.pushes, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
