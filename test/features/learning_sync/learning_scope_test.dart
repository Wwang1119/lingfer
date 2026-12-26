import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/features/auth/data/auth_api_client.dart';
import 'package:lingfer/features/auth/domain/auth_controller.dart';
import 'package:lingfer/features/auth/domain/auth_models.dart';
import 'package:lingfer/features/learning_sync/data/learning_profiles.dart';
import 'package:lingfer/features/learning_sync/domain/learning_controller.dart';
import 'package:lingfer/features/learning_sync/domain/learning_scope.dart';
import 'package:lingfer/features/learning_sync/domain/sync_models.dart';
import 'package:lingfer/features/lexicon/data/lexicon_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'learning_journal_test.dart' show save;
import 'sync_fixture.dart';

class _Sessions extends AuthController {
  @override
  AuthState build() => const AuthState.signedOut();

  void switchTo(String? user, String device) {
    state = user == null
        ? const AuthState.signedOut()
        : AuthState(
            status: AuthStatus.signedIn,
            serverVerified: true,
            user: AuthUser(
              id: user,
              maskedEmail: 'a***@example.invalid',
              status: 'active',
              planTier: 'free',
              createdAtEpochSeconds: 10000,
            ),
            session: AuthSession(
              sessionId: device,
              accessToken: 'synthetic',
              refreshToken: 'synthetic',
              accessExpiresAtEpochSeconds: 2000000000,
              refreshExpiresAtEpochSeconds: 2010000000,
            ),
          );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'guest, account A and account B retain different databases and callbacks across login',
    () async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final root = Directory.systemTemp.createTempSync('learning_identity_');
      addTearDown(() => root.delete(recursive: true));
      final profiles = LearningProfiles(root);
      final guest = AppDatabase.inMemory();
      addTearDown(guest.close);
      await save(guest, lemma: 'guest');
      final a = SyncFixture(), b = SyncFixture();
      final api = AuthApiClient(baseUrl: 'https://example.invalid');
      addTearDown(api.dispose);
      final sessions = _Sessions();
      final stopped = <Future<void>>[];
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          authControllerProvider.overrideWith(() => sessions),
          authApiClientProvider.overrideWithValue(api),
          learningPilotProvider.overrideWithValue(true),
          learningProfilesProvider.overrideWithValue(profiles),
          learningRemoteFactoryProvider.overrideWithValue(
            (identity) =>
                () => identity.userId == 'first' ? a : b,
          ),
          lexiconDataSourceProvider.overrideWith(
            (ref) async => InMemoryLexiconDataSource(),
          ),
          appDatabaseProvider.overrideWith((ref) {
            final owner = ref.watch(activeProfileProvider);
            if (owner == null) return guest;
            final scoped = profiles.open(owner);
            ref.onDispose(() => stopped.add(scoped.close()));
            return scoped;
          }),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await Future.wait(stopped);
      });
      final subscription = container.listen(
        learningControllerProvider,
        (_, _) {},
        fireImmediately: true,
      );
      expect(subscription.read(), isNull);
      expect(container.read(appDatabaseProvider), same(guest));
      Future<LearningController> start(String user, {bool copy = false}) async {
        sessions.switchTo(user, 'session-$user');
        final login = subscription.read()!;
        expect(login.db, same(guest));
        expect(login.active, isFalse);
        final preview = await login.preview();
        expect(preview.newProfile, isTrue);
        await login.enable(
          preview,
          const SyncOptions(),
          copyGuest: copy,
          confirmReset: false,
        );
        await container.pump();
        final ctrl = subscription.read()!;
        await ctrl.refreshLocal();
        expect(ctrl.identity.userId, user);
        expect(ctrl.db, isNot(same(guest)));
        expect(ctrl.active, isTrue);
        return ctrl;
      }

      final first = await start('first', copy: true);
      await save(first.db, lemma: 'private');
      a.waiting = Completer<void>();
      final pending = first.sync();
      await a.sent.future;
      sessions.switchTo(null, '');
      expect(subscription.read(), isNull);
      expect(container.read(appDatabaseProvider), same(guest));
      expect(a.closed, isTrue);
      a.waiting!.complete();
      await pending;
      expect(await guest.vocabDao.getVocabByLemma('private'), isNull);
      final second = await start('second');
      expect(second.identity.owner, isNot(first.identity.owner));
      expect(await second.db.vocabDao.getVocabByLemma('guest'), isNull);
      expect(await second.db.vocabDao.getVocabByLemma('private'), isNull);
      await save(second.db, lemma: 'second');
      await second.sync();
      expect(b.pushes, 1);
      sessions.switchTo('first', 'different-login');
      final restored = subscription.read()!;
      await restored.refreshLocal();
      expect(restored.identity.owner, first.identity.owner);
      expect(restored.active, isFalse);
      expect(restored.summary!.pending, greaterThan(0));
      expect(await restored.db.vocabDao.getVocabByLemma('private'), isNotNull);
      expect(await restored.db.vocabDao.getVocabByLemma('guest'), isNotNull);
      expect(await restored.db.vocabDao.getVocabByLemma('second'), isNull);
      await restored.sync();
      expect(a.pushes, 1);
      expect(b.pushes, 1);
    },
  );
}
