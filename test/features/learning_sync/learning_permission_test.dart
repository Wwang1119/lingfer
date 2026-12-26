import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/features/learning_sync/data/learning_journal.dart';
import 'package:lingfer/features/learning_sync/data/learning_profiles.dart';
import 'package:lingfer/features/learning_sync/domain/learning_controller.dart';
import 'package:lingfer/features/learning_sync/domain/sync_models.dart';

import 'learning_journal_test.dart' show save;
import 'sync_fixture.dart';

void main() {
  late Directory root;
  late AppDatabase db;
  late SyncFixture service;
  late LearningJournal journal;
  setUp(() {
    final previous = driftRuntimeOptions.dontWarnAboutMultipleDatabases;
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    addTearDown(
      () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = previous,
    );
    root = Directory.systemTemp.createTempSync('learning_pause_');
    db = AppDatabase.inMemory();
    service = SyncFixture();
  });
  tearDown(() async {
    await db.close();
    await root.delete(recursive: true);
  });

  Future<LearningController> setup({bool disk = false}) async {
    if (disk) {
      final profiles = LearningProfiles(root);
      await profiles.prepare(
        guest: db,
        owner: sampleOwner,
        copyGuest: false,
        check: () {},
      );
      await db.close();
      db = profiles.open(sampleOwner);
      journal = db.learningChanges! as LearningJournal;
    } else {
      journal = LearningJournal(db, sampleOwner);
    }
    await service.enable(null, const SyncOptions());
    await journal.configure(
      generation: sampleEpoch,
      session: service.device,
      options: const SyncOptions(),
    );
    await save(db);
    final ctrl = service.controller(db, root);
    if (!disk) addTearDown(ctrl.dispose);
    await ctrl.refreshLocal();
    expect(ctrl.active, isTrue);
    return ctrl;
  }

  test(
    'A preview belongs to the controller that inspected it, even for two empty clouds',
    () async {
      final a = service.controller(db, root);
      final other = SyncFixture();
      final b = other.controller(db, root, session: 'other-login');
      addTearDown(a.dispose);
      addTearDown(b.dispose);
      final plan = await a.preview();
      await expectLater(
        b.enable(
          plan,
          const SyncOptions(examples: true),
          copyGuest: true,
          confirmReset: false,
        ),
        throwsA(isA<SyncFailure>()),
      );
      expect(other.requests, 0);
      expect(other.enabled, isFalse);
      expect(LearningProfiles(root).exists(sampleOwner), isFalse);
    },
  );

  test(
    'An old preview cannot undo pause or authorize a newer scope selection',
    () async {
      final ctrl = await setup();
      final first = await ctrl.preview();
      final second = await ctrl.preview();
      final calls = service.requests;
      await expectLater(
        ctrl.enable(
          first,
          const SyncOptions(examples: true),
          copyGuest: false,
          confirmReset: false,
        ),
        throwsA(isA<SyncFailure>()),
      );
      expect(service.requests, calls);
      await ctrl.pause();
      await expectLater(
        ctrl.enable(
          second,
          const SyncOptions(),
          copyGuest: false,
          confirmReset: false,
        ),
        throwsA(isA<SyncFailure>()),
      );
      expect(ctrl.active, isFalse);
      expect(service.enabled, isFalse);
      expect(service.pushes, 0);
    },
  );

  for (final online in [false, true]) {
    test(
      'Interruption between recording a pause and updating the local grant stays paused after restart, online=$online',
      () async {
        final ctrl = await setup(disk: true);
        service.online = online;
        await db.customStatement("""
        CREATE TRIGGER reject_state BEFORE UPDATE OF enabled ON learning_state
        WHEN NEW.enabled=0 BEGIN SELECT RAISE(ABORT,'fixture busy'); END
      """);
        await ctrl.pause();
        expect(ctrl.active, isFalse);
        expect(ctrl.issue?.code, 'pause_incomplete');
        expect(service.disabled, 1);
        expect(service.enabled, !online);
        expect(await journal.matchesSession(service.device), isFalse);
        expect(await journal.needsRevocation(service.device), isTrue);
        ctrl.foreground(false);
        await db.customStatement('DROP TRIGGER reject_state');
        ctrl.dispose();
        await db.close();
        db = LearningProfiles(root).open(sampleOwner);
        journal = db.learningChanges! as LearningJournal;
        service.online = true;
        final restart = service.controller(db, root);
        addTearDown(restart.dispose);
        await restart.refreshLocal();
        expect(restart.active, isFalse);
        await restart.sync();
        expect(service.pushes, 0);
        await restart.pause();
        expect(restart.issue, isNull);
        expect(service.enabled, isFalse);
        expect(await journal.needsRevocation(service.device), isFalse);
        expect((await journal.summary()).pending, 1);
      },
    );
  }

  test(
    'Failed profile switch leaves neither a reusable local permission nor automatic sends',
    () async {
      await save(db);
      final ctrl = service.controller(
        db,
        root,
        activate: (_) async {
          service.online = false;
          throw SyncFailure.stopped;
        },
      );
      addTearDown(ctrl.dispose);
      final preview = await ctrl.preview();
      await expectLater(
        ctrl.enable(
          preview,
          const SyncOptions(),
          copyGuest: true,
          confirmReset: false,
        ),
        throwsA(isA<SyncFailure>()),
      );
      expect(service.disabled, 1);
      service.online = true;
      final profile = LearningProfiles(root).open(sampleOwner);
      addTearDown(profile.close);
      final scoped = profile.learningChanges! as LearningJournal;
      expect(await scoped.matchesSession(service.device), isFalse);
      expect(await scoped.needsRevocation(service.device), isTrue);
      final restarted = service.controller(profile, root);
      addTearDown(restarted.dispose);
      await restarted.refreshLocal();
      await restarted.sync();
      expect(service.pushes, 0);
      expect(await profile.vocabDao.getVocabByLemma('bank'), isNotNull);
    },
  );
  test(
    'A failed attempt to stop sending examples never falls back to the old grant',
    () async {
      final ctrl = await setup();
      const broad = SyncOptions(examples: true, positions: true);
      await ctrl.enable(
        await ctrl.preview(),
        broad,
        copyGuest: false,
        confirmReset: false,
      );
      expect(ctrl.active, isTrue);
      expect((await journal.summary()).options, broad);
      final preview = await ctrl.preview();
      final pushes = service.pushes;
      service.online = false;
      await expectLater(
        ctrl.enable(
          preview,
          const SyncOptions(),
          copyGuest: false,
          confirmReset: false,
        ),
        throwsA(isA<SyncFailure>()),
      );
      expect(ctrl.active, isFalse);
      expect(ctrl.canRetryPause, isTrue);
      await save(db, lemma: 'river');
      service.online = true;
      await ctrl.sync();
      expect(service.pushes, pushes);
      await ctrl.pause();
      expect(service.enabled, isFalse);
      await ctrl.enable(
        await ctrl.preview(),
        const SyncOptions(),
        copyGuest: false,
        confirmReset: false,
      );
      expect(ctrl.active, isTrue);
      expect(service.options.examples, isFalse);
      expect((await journal.summary()).held, greaterThan(0));
    },
  );

  test(
    'Memory blocks retries after both SQLite writes fail, and permits an explicit recovery',
    () async {
      final ctrl = await setup();
      await db.customStatement(
        """CREATE TRIGGER reject_pause BEFORE INSERT ON learning_revocation
      BEGIN SELECT RAISE(ABORT,'fixture full'); END""",
      );
      await db.customStatement(
        """CREATE TRIGGER reject_state BEFORE UPDATE OF enabled ON learning_state
      BEGIN SELECT RAISE(ABORT,'fixture full'); END""",
      );
      service.online = false;
      await ctrl.pause();
      expect(ctrl.canRetryPause, isTrue);
      ctrl.foreground(false);
      ctrl.foreground(true);
      service.online = true;
      await ctrl.refreshLocal();
      await ctrl.sync();
      expect(ctrl.active, isFalse);
      expect(service.pushes, 0);
      await db.customStatement('DROP TRIGGER reject_state');
      await db.customStatement('DROP TRIGGER reject_pause');
      await ctrl.pause();
      expect(ctrl.issue, isNull);
      expect(service.enabled, isFalse);
    },
  );
}
