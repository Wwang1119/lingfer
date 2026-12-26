import 'dart:async';

import '../domain/sync_models.dart';
import 'learning_journal.dart';
import 'sync_api.dart';

/// One flight per authenticated session. HTTP never runs inside a Drift transaction.
class SyncEngine {
  SyncEngine({
    required this.journal,
    required this.remote,
    required this.sessionId,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;
  final LearningJournal journal;
  final LearningRemote remote;
  final String sessionId;
  final DateTime Function() _now;
  Future<SyncSummary>? _job;
  bool _stopped = false;

  void close() {
    _stopped = true;
    remote.close();
  }

  void _check() {
    if (_stopped) throw SyncFailure.stopped;
  }

  Future<SyncSummary> run() {
    if (_job != null) return _job!;
    return _job = _sync().whenComplete(() => _job = null);
  }

  Future<SyncSummary> _sync() async {
    _check();
    final local = await journal.summary();
    final generation = local.generation;
    if (!local.enabled ||
        generation == null ||
        !await journal.matchesSession(sessionId)) {
      throw SyncFailure.unauthorized;
    }
    _check();
    final state = await remote.status();
    _check();
    if (state.generation != generation) throw SyncFailure.changed;
    if (!state.enabled || state.options != local.options) {
      throw const SyncFailure('scope_disabled', '授权范围已变化，请重新确认同步内容。');
    }

    // Seed only a bounded number of objects at a time. Flush the outbox before
    // accepting a newer server snapshot of the same key.
    while (true) {
      _check();
      final captured = await journal.captureBatch();
      while (true) {
        _check();
        final operations = await journal.nextBatch(generation);
        if (operations.isEmpty) break;
        _check();
        final outcomes = await remote.push(generation, operations);
        _check();
        if (outcomes.length != operations.length) throw SyncFailure.malformed;
        await journal.acknowledge(generation, outcomes);
      }
      if (captured == 0) break;
    }
    var cursor = local.cursor;
    while (true) {
      _check();
      final page = await remote.pull(generation, cursor);
      _check();
      if (page.more && page.cursor == cursor) throw SyncFailure.malformed;
      await journal.applyPage(generation, cursor, page);
      cursor = page.cursor;
      if (!page.more) break;
    }
    _check();
    await journal.finish(generation, _now());
    return journal.summary();
  }
}
