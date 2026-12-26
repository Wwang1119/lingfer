import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingfer/features/auth/domain/auth_models.dart';
import 'package:lingfer/features/learning_sync/data/sync_api.dart';
import 'package:lingfer/features/learning_sync/domain/sync_models.dart';

import 'sync_fixture.dart';

const _identity = 'synthetic';
const _device = 'session';
StoredAuthSnapshot _credentials({
  String user = _identity,
  String device = _device,
}) => StoredAuthSnapshot(
  user: AuthUser(
    id: user,
    maskedEmail: '',
    status: 'active',
    planTier: 'free',
    createdAtEpochSeconds: 1,
  ),
  session: AuthSession(
    sessionId: device,
    accessToken: 'test-only',
    refreshToken: 'unused',
    accessExpiresAtEpochSeconds: 1000,
    refreshExpiresAtEpochSeconds: 2000,
  ),
);

http.Response _success(SyncMap fields) => http.Response(
  jsonEncode({
    'user_id': _identity,
    'protocol': 1,
    'generation': sampleEpoch,
    ...fields,
  }),
  200,
);

SyncApi _remote(
  MockClientHandler handler, {
  String origin = 'https://example.invalid',
  Future<StoredAuthSnapshot> Function(bool)? session,
}) {
  final service = SyncApi(
    client: MockClient(handler),
    baseUrl: origin,
    owner: _identity,
    sessionId: _device,
    session: session ?? (_) async => _credentials(),
  );
  addTearDown(service.close);
  return service;
}

void main() {
  test(
    'insecure origin, mismatched identity or session rejected before sending',
    () async {
      var calls = 0;
      Future<http.Response> send(http.Request req) async {
        calls++;
        return _success({});
      }

      for (final service in [
        _remote(send, origin: 'http://example.invalid'),
        _remote(send, origin: 'https://other@example.invalid'),
        _remote(send, session: (_) async => _credentials(user: 'different')),
        _remote(send, session: (_) async => _credentials(device: 'different')),
      ]) {
        await expectLater(service.status(), throwsA(SyncFailure.unauthorized));
      }
      expect(calls, 0);
    },
  );
  test(
    'a 401 allows one refreshed session, never a retry across accounts',
    () async {
      final calls = <bool>[];
      var sent = 0;
      final api = _remote(
        (req) async {
          expect(req.url.path, '/v1/sync/status');
          expect(req.headers['X-Lingfer-Sync'], '1');
          expect(req.headers['Authorization'], 'Bearer test-only');
          sent++;
          return http.Response('unauthorized', 401);
        },
        session: (force) async {
          calls.add(force);
          return _credentials(user: force ? 'someone-else' : _identity);
        },
      );
      await expectLater(api.status(), throwsA(SyncFailure.unauthorized));
      expect(calls, [false, true]);
      expect(sent, 1);
    },
  );

  test('closing while authenticating discards the late token', () async {
    final wait = Completer<StoredAuthSnapshot>();
    var sent = false;
    final api = _remote((_) async {
      sent = true;
      return _success({});
    }, session: (_) => wait.future);
    final request = api.status();
    api.close();
    wait.complete(_credentials());
    await expectLater(request, throwsA(SyncFailure.stopped));
    expect(sent, isFalse);
  });

  test(
    'wrong owner, stale cursors, duplicate sequences and foreign operations are rejected',
    () async {
      const tombstone = {
        'kind': 'word',
        'key': 'en:bank',
        'last_action': 'delete',
        'payload': null,
        'sequence': 2,
        'revision': 2,
      };
      for (final override in [
        {'user_id': 'other'},
        {'protocol': 2},
        {'generation': 'different'},
        {'cursor': '$sampleEpoch.0'},
        {'cursor': 'invalid'},
        {
          'changes': [tombstone, tombstone],
        },
        {
          'changes': [
            {...tombstone, 'last_action': 'unknown'},
          ],
        },
        {'more': true, 'cursor': '$sampleEpoch.4'},
        {'more': true, 'changes': []},
      ]) {
        final api = _remote(
          (_) async => _success({
            'cursor': '$sampleEpoch.2',
            'more': false,
            'changes': [tombstone],
            ...override,
          }),
        );
        await expectLater(
          api.pull(sampleEpoch, '$sampleEpoch.1'),
          throwsA(SyncFailure.malformed),
        );
      }
      final api = _remote(
        (_) async => _success({
          'outcomes': [
            {
              'op_id': 'different',
              'status': 'applied',
              'revision': 2,
              'sequence': 3,
              'replayed': false,
            },
          ],
        }),
      );
      await expectLater(
        api.push(sampleEpoch, [
          const SyncOperation(
            id: 'mine',
            key: 'en:bank',
            kind: 'word',
            base: 1,
            action: 'delete',
            payload: null,
          ),
        ]),
        throwsA(SyncFailure.malformed),
      );
    },
  );
}
