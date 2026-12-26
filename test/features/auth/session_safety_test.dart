import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lingfer/features/auth/data/auth_api_client.dart';
import 'package:lingfer/features/auth/data/auth_session_store.dart';
import 'package:lingfer/features/auth/domain/auth_controller.dart';
import 'package:lingfer/features/auth/domain/auth_models.dart';

StoredAuthSnapshot _sample(String user, {bool expired = false}) {
  final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  return StoredAuthSnapshot(
    user: AuthUser(
      id: user,
      maskedEmail: 'f***@example.invalid',
      status: 'active',
      planTier: 'free',
      createdAtEpochSeconds: now - 60,
    ),
    session: AuthSession(
      sessionId: 's-$user',
      accessToken: 'ticket-$user',
      refreshToken: 'renew-$user',
      accessExpiresAtEpochSeconds: now + (expired ? -10 : 3600),
      refreshExpiresAtEpochSeconds: now + 86000,
    ),
  );
}

class _SlowStore extends InMemoryAuthSessionStore {
  final started = Completer<void>();
  final writable = Completer<void>();
  bool failClear = false;
  @override
  Future<void> writeSnapshot(StoredAuthSnapshot snapshot) async {
    if (!started.isCompleted) started.complete();
    await writable.future;
    await super.writeSnapshot(snapshot);
  }

  @override
  Future<void> clear() async {
    if (failClear) throw StateError('store unavailable');
    await super.clear();
  }
}

http.Response _reply(Map<String, dynamic> data) =>
    http.Response.bytes(utf8.encode(jsonEncode(data)), 200);

ProviderContainer _container(AuthSessionStore store, MockClient mock) {
  final api = AuthApiClient(
    baseUrl: 'https://example.invalid',
    httpClient: mock,
  );
  final container = ProviderContainer(
    overrides: [
      authSessionStoreProvider.overrideWithValue(store),
      authApiClientProvider.overrideWithValue(api),
    ],
  );
  addTearDown(container.dispose);
  addTearDown(api.dispose);
  return container;
}

Future<void> _settle() async {
  for (var i = 0; i < 6; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  test(
    'failed deletion persists a boolean fence and retries before offline restore',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final secure = _SlowStore()
        ..rawJson = jsonEncode(_sample('original').toJson())
        ..failClear = true;
      final first = RecoverableAuthStore(secure, prefs);
      await expectLater(first.clear(), throwsStateError);
      expect(secure.rawJson, isNotNull);
      await prefs.reload();
      expect(prefs.getKeys().map(prefs.get), [true]);

      final restarted = RecoverableAuthStore(secure, prefs);
      final scope = _container(
        restarted,
        MockClient((_) async => fail('never restore a blocked session')),
      );
      scope.read(authControllerProvider);
      await _settle();
      expect(scope.read(authControllerProvider).isSignedIn, isFalse);
      expect(
        scope.read(authControllerProvider).statusBanner,
        contains('未确认清除'),
      );
      expect(secure.rawJson, isNotNull);

      secure.failClear = false;
      expect(await restarted.readSnapshot(), isNull);
      expect(secure.rawJson, isNull);
      await prefs.reload();
      expect(prefs.getKeys(), isEmpty);
    },
  );

  test(
    'fresh login after interrupted logout can survive a subsequent restart',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final secure = _SlowStore()
        ..rawJson = jsonEncode(_sample('a').toJson())
        ..failClear = true;
      final store = RecoverableAuthStore(secure, prefs);
      await expectLater(store.clear(), throwsStateError);
      secure.failClear = false;
      secure.writable.complete();
      await store.writeSnapshot(_sample('b'));
      await prefs.reload();
      expect(
        (await RecoverableAuthStore(secure, prefs).readSnapshot())?.user.id,
        'b',
      );
      expect(prefs.getKeys(), isEmpty);
    },
  );

  test(
    'logout after validation but before secure write cannot resurrect the session',
    () async {
      final store = _SlowStore()..rawJson = jsonEncode(_sample('a').toJson());
      final c = _container(
        store,
        MockClient((request) async => _reply(_sample('a').toJson())),
      );
      final notifier = c.read(authControllerProvider.notifier);
      await store.started.future;
      final exit = notifier.signOut();
      expect(c.read(authControllerProvider).serverVerified, isFalse);
      store.writable.complete();
      await exit;
      await _settle();
      expect(c.read(authControllerProvider).isSignedIn, isFalse);
      expect(await store.readSnapshot(), isNull);
    },
  );

  test(
    'stale sign-in and conflicting server identity are never accepted',
    () async {
      final store = InMemoryAuthSessionStore();
      final first = Completer<http.Response>();
      final c = _container(
        store,
        MockClient((request) async {
          final body = jsonDecode(request.body) as Map;
          if (body['code'] == '101010') return first.future;
          return _reply(_sample('b').toJson());
        }),
      );
      final notifier = c.read(authControllerProvider.notifier);
      await _settle();
      final stale = notifier.verifyAndSignIn(
        email: 'a@example.invalid',
        code: '101010',
      );
      await _settle();
      await notifier.verifyAndSignIn(
        email: 'b@example.invalid',
        code: '202020',
      );
      first.complete(_reply(_sample('a').toJson()));
      await expectLater(stale, throwsA(isA<AuthException>()));
      expect(c.read(authControllerProvider).user?.id, 'b');
      expect((await store.readSnapshot())?.user.id, 'b');
      final other = _container(
        store,
        MockClient((_) async => _reply(_sample('a').toJson())),
      );
      other.read(authControllerProvider);
      await _settle();
      expect(other.read(authControllerProvider).isSignedIn, isFalse);
      expect(await store.readSnapshot(), isNull);
    },
  );

  test(
    'cold restore and repeated session requests rotate an expired token exactly once',
    () async {
      final store = InMemoryAuthSessionStore()
        ..rawJson = jsonEncode(_sample('a', expired: true).toJson());
      final ready = Completer<http.Response>();
      var rotations = 0;
      final c = _container(
        store,
        MockClient((request) {
          expect(request.url.path, '/v1/auth/refresh');
          rotations++;
          return ready.future;
        }),
      );
      final notifier = c.read(authControllerProvider.notifier);
      await _settle();
      expect(c.read(authControllerProvider).isSignedIn, isTrue);
      expect(c.read(authControllerProvider).serverVerified, isFalse);
      final results = Future.wait([
        for (var i = 0; i < 8; i++) notifier.verifiedSession(),
      ]);
      ready.complete(_reply(_sample('a').toJson()));
      expect((await results).map((s) => s.user.id).toSet(), {'a'});
      expect(c.read(authControllerProvider).serverVerified, isTrue);
      expect(rotations, 1);
    },
  );

  test(
    'no confirmation or malformed response leaves account and local credentials intact',
    () async {
      final store = InMemoryAuthSessionStore()
        ..rawJson = jsonEncode(_sample('a').toJson());
      final c = _container(
        store,
        MockClient(
          (request) async => request.method == 'DELETE'
              ? _reply({'deleted': false})
              : _reply(_sample('a').toJson()),
        ),
      );
      final notifier = c.read(authControllerProvider.notifier);
      await _settle();
      await expectLater(
        notifier.deleteAccount(),
        throwsA(isA<AuthException>()),
      );
      expect(c.read(authControllerProvider).isSignedIn, isTrue);
      expect(c.read(authControllerProvider).isBusy, isFalse);
      expect(await store.readSnapshot(), isNotNull);
    },
  );

  test(
    'secure storage failure does not trap a user inside the account',
    () async {
      final store = _SlowStore()..failClear = true;
      final c = _container(store, MockClient((_) async => _reply({})));
      await c.read(authControllerProvider.notifier).signOut();
      expect(c.read(authControllerProvider).isSignedIn, isFalse);
      expect(c.read(authControllerProvider).statusBanner, contains('未确认清除'));
    },
  );

  test(
    'account transport blocks redirects, oversized and invalid responses, times out stalled bodies',
    () async {
      for (final reply in [
        http.Response('', 302, headers: {'location': 'https://other.invalid'}),
        http.Response('x' * 70000, 200),
        http.Response('<html>OK</html>', 200),
        _reply({'user': {}, 'session': {}}),
      ]) {
        final client = AuthApiClient(
          baseUrl: 'https://auth.example',
          httpClient: MockClient((request) async {
            expect(request.followRedirects, isFalse);
            return reply;
          }),
        );
        await expectLater(
          client.deleteAccount('synthetic'),
          throwsA(isA<AuthException>()),
        );
        client.dispose();
      }
      final held = StreamController<List<int>>();
      final client = AuthApiClient(
        baseUrl: 'https://example.invalid',
        timeout: const Duration(milliseconds: 45),
        httpClient: MockClient.streaming(
          (_, body) async => http.StreamedResponse(held.stream, 200),
        ),
      );
      await expectLater(
        client.getMe('synthetic'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.code,
            'code',
            AuthErrorCode.network,
          ),
        ),
      );
      expect(held.hasListener, isFalse);
      await held.close();
      client.dispose();
    },
  );
}
