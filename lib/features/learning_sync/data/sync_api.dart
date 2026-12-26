import 'dart:async';

import 'package:http/http.dart' as http;

import '../../auth/data/account_transport.dart';
import '../../auth/data/auth_api_client.dart';
import '../../auth/domain/auth_models.dart';
import '../domain/sync_models.dart';

abstract interface class LearningRemote {
  Future<SyncGrant> status();
  Future<SyncGrant> enable(String? generation, SyncOptions options);
  Future<void> disable();
  Future<String> erase(String generation);
  Future<List<SyncAck>> push(String generation, List<SyncOperation> operations);
  Future<SyncPage> pull(String generation, String cursor);
  void close();
}

class SyncApi implements LearningRemote {
  SyncApi({
    required String baseUrl,
    required this.owner,
    required this.sessionId,
    required this.session,
    http.Client? client,
    this.timeout = const Duration(seconds: 20),
  }) : baseUrl = AuthApiClient.normalizeBaseUrl(baseUrl),
       _client = client ?? http.Client();

  final String baseUrl;
  final String owner;
  final String sessionId;
  final Future<StoredAuthSnapshot> Function(bool refresh) session;
  final http.Client _client;
  final Duration timeout;
  final Completer<void> _stop = Completer<void>();

  @override
  void close() {
    if (_stop.isCompleted) return;
    _stop.complete();
    _client.close();
  }

  void _active() {
    if (_stop.isCompleted) throw SyncFailure.stopped;
  }

  @override
  Future<SyncGrant> status() async =>
      SyncGrant.fromJson(await _request('GET', 'status'));

  @override
  Future<SyncGrant> enable(String? generation, SyncOptions options) async {
    final grant = SyncGrant.fromJson(
      await _request(
        'POST',
        'enable',
        body: {'generation': generation, ...options.toJson()},
      ),
    );
    if (!grant.enabled ||
        grant.options != options ||
        generation != null && generation != grant.generation) {
      throw SyncFailure.malformed;
    }
    return grant;
  }

  @override
  Future<void> disable() async {
    final data = await _request('POST', 'disable', body: {});
    if (data['enabled'] != false) throw SyncFailure.malformed;
  }

  @override
  Future<String> erase(String generation) async {
    final data = await _request(
      'DELETE',
      'cloud',
      body: {'generation': generation, 'confirm': true},
    );
    final replacement = data['generation'];
    if (data['deleted'] != true ||
        data['enabled'] != false ||
        replacement is! String ||
        replacement == generation ||
        !SyncKeys.epoch.hasMatch(replacement)) {
      throw SyncFailure.malformed;
    }
    return replacement;
  }

  @override
  Future<List<SyncAck>> push(
    String generation,
    List<SyncOperation> operations,
  ) async {
    final data = await _request(
      'POST',
      'push',
      body: {
        'generation': generation,
        'operations': operations.map((e) => e.toJson()).toList(),
      },
    );
    final outcomes = data['outcomes'];
    if (data['generation'] != generation ||
        outcomes is! List ||
        outcomes.length != operations.length) {
      throw SyncFailure.malformed;
    }
    final results = <SyncAck>[];
    for (var i = 0; i < operations.length; i++) {
      final op = operations[i], row = outcomes[i];
      if (row is! SyncMap ||
          row['op_id'] != op.id ||
          !const {'applied', 'unchanged', 'conflict'}.contains(row['status']) ||
          row['revision'] is! int ||
          row['sequence'] is! int ||
          row['replayed'] is! bool) {
        throw SyncFailure.malformed;
      }
      final revision = row['revision'] as int,
          sequence = row['sequence'] as int;
      final conflict = row['status'] == 'conflict';
      if (revision < 0 ||
          sequence < 0 ||
          !conflict &&
              (revision == 0 ||
                  sequence == 0 ||
                  revision < op.base ||
                  row['status'] == 'applied' && revision == op.base)) {
        throw SyncFailure.malformed;
      }
      final current = row['current'] == null
          ? null
          : SyncSnapshot.parse(row['current']);
      if (conflict &&
              (!row.containsKey('current') ||
                  revision > 0 && current == null) ||
          current != null &&
              (!conflict ||
                  current.key != op.key ||
                  current.kind != op.kind ||
                  current.revision < revision ||
                  current.sequence < sequence)) {
        throw SyncFailure.malformed;
      }
      results.add(
        SyncAck(op, row['status'] as String, revision, sequence, current),
      );
    }
    return results;
  }

  int _sequence(String generation, String cursor) {
    if (cursor.isEmpty) return 0;
    final parts = cursor.split('.');
    if (parts.length != 2 ||
        parts.first != generation ||
        !RegExp(r'^[0-9]{1,16}$').hasMatch(parts.last)) {
      throw SyncFailure.malformed;
    }
    return int.parse(parts.last);
  }

  @override
  Future<SyncPage> pull(String generation, String cursor) async {
    if (!SyncKeys.epoch.hasMatch(generation)) throw SyncFailure.malformed;
    var previous = _sequence(generation, cursor);
    final data = await _request(
      'GET',
      'pull',
      query: {
        'generation': generation,
        if (cursor.isNotEmpty) 'cursor': cursor,
        'limit': '64',
      },
    );
    final next = data['cursor'], rows = data['changes'], more = data['more'];
    if (data['generation'] != generation ||
        more is! bool ||
        next is! String ||
        next.isEmpty ||
        rows is! List ||
        rows.length > 64 ||
        more && rows.isEmpty) {
      throw SyncFailure.malformed;
    }
    final bound = _sequence(generation, next);
    final changes = <SyncSnapshot>[];
    for (final row in rows) {
      final object = SyncSnapshot.parse(row);
      if (object.sequence <= previous || object.sequence > bound) {
        throw SyncFailure.malformed;
      }
      previous = object.sequence;
      changes.add(object);
    }
    if (bound < previous || more && bound != previous) {
      throw SyncFailure.malformed;
    }
    return (cursor: next, more: more, changes: changes);
  }

  Future<SyncMap> _request(
    String method,
    String route, {
    SyncMap? body,
    Map<String, String>? query,
  }) async {
    _active();
    if (baseUrl.isEmpty || owner.isEmpty || sessionId.isEmpty) {
      throw SyncFailure.unauthorized;
    }
    final uri = Uri.parse(
      '$baseUrl/v1/sync/$route',
    ).replace(queryParameters: query);
    for (final refresh in [false, true]) {
      _active();
      final auth = await session(refresh);
      _active();
      if (auth.user.id != owner ||
          auth.session.sessionId != sessionId ||
          !auth.user.isActive ||
          auth.session.accessToken.isEmpty) {
        throw SyncFailure.unauthorized;
      }
      final response = await sendAccountJson(
        client: _client,
        method: method,
        uri: uri,
        timeout: timeout,
        body: body,
        accessToken: auth.session.accessToken,
        maxBytes: 512 * 1024,
        cancel: _stop.future,
        syncProtocol: 1,
      );
      _active();
      final data = response.data;
      if (response.status == 401) continue;
      if (response.status == 200) {
        if (data['user_id'] != owner || data['protocol'] != 1) {
          throw SyncFailure.malformed;
        }
        return data;
      }
      final error = data['error'];
      final code = error is SyncMap ? error['code'] : null;
      if (code == 'generation_changed') throw SyncFailure.changed;
      if (code == 'scope_disabled' || code == 'sync_disabled') {
        throw const SyncFailure('scope_disabled', '此会话的同步授权已变化。请重新选择范围。');
      }
      throw switch (response.status) {
        404 => const SyncFailure('unavailable', '当前账号服务尚未开放学习同步，本机阅读不受影响。'),
        426 => const SyncFailure('upgrade', '请更新语渡后再同步。本机记录仍保留。'),
        507 => const SyncFailure('full', '云端空间不足，请导出本机记录后稍后重试。'),
        400 || 409 || 413 || 415 || 422 => SyncFailure.malformed,
        _ => const SyncFailure('busy', '学习同步暂不可用，请稍后重试。'),
      };
    }
    throw SyncFailure.unauthorized;
  }
}
