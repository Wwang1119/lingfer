import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/providers.dart';
import '../../auth/domain/auth_controller.dart';
import '../../auth/domain/auth_models.dart';
import '../../lexicon/data/lexicon_repository.dart';
import '../data/learning_journal.dart';
import '../data/learning_profiles.dart';
import '../data/sync_api.dart';
import '../data/sync_engine.dart';
import 'learning_scope.dart';
import 'sync_models.dart';

part 'learning_consent.dart';

typedef RemoteFactory = LearningRemote Function();

/// One controller per active session. Local changes continue even when the
/// service cannot be reached. Timers only run for the consenting foreground app.
class LearningController extends ChangeNotifier {
  LearningController({
    required this.identity,
    required this.db,
    required this.profiles,
    required this.remoteFactory,
    required this.activate,
    required this.dictionary,
    required this.isCurrent,
    bool foreground = true,
  }) : _foreground = foreground {
    if (journal != null) {
      _mutations = db.tableUpdates().listen((_) => _dirty());
      unawaited(refreshLocal(start: true));
    }
  }

  final LearningIdentity identity;
  final AppDatabase db;
  final LearningProfiles profiles;
  final RemoteFactory remoteFactory;
  final Future<void> Function(String owner) activate;
  final Future<String Function(String)> Function() dictionary;
  final bool Function() isCurrent;
  LearningJournal? get journal => db.learningChanges as LearningJournal?;
  StreamSubscription<Object?>? _mutations;
  Timer? _poll;
  Timer? _debounce;
  bool _pendingPoll = false;
  SyncPreview? _lastPreview;
  static const _incompletePause = SyncFailure(
    'pause_incomplete',
    '本次已停止发送，但暂停设置未完整保存。请检查本机空间并重试撤销授权。',
  );
  bool get canRetryPause => issue == _incompletePause || issue == _unconfirmed;
  static const _unconfirmed = SyncFailure(
    'revocation_pending',
    '本机已暂停。服务端未确认撤销这次授权，请联网后重试。',
  );
  LearningRemote? _remote;
  SyncEngine? _engine;
  bool _alive = true;
  bool _foreground;
  int _serial = 0;
  int _failures = 0;
  bool busy = false;
  bool granted = false;
  bool get active => summary?.enabled == true && granted;
  SyncSummary? summary;
  SyncFailure? issue;
  bool get canRetry =>
      issue == null ||
      const {'busy', 'offline', 'storage'}.contains(issue!.code);

  bool get _current => _alive && isCurrent();
  void _check(int serial) {
    if (!_current || _serial != serial) throw SyncFailure.stopped;
  }

  void _notify() {
    if (_current) notifyListeners();
  }

  SyncFailure _problem(Object err) {
    if (err is SyncFailure) return err;
    if (err is AuthException) {
      if (err.isUnauthorized) return SyncFailure.unauthorized;
      return SyncFailure('offline', err.userMessage);
    }
    return const SyncFailure('storage', '本机写入或读取失败。请检查可用空间，记录仍保留在本机。');
  }

  void _dirty() {
    if (!_alive || busy || _debounce?.isActive == true) return;
    _debounce = Timer(const Duration(milliseconds: 500), () {
      unawaited(refreshLocal());
    });
  }

  Future<void> refreshLocal({bool start = false}) async {
    final serial = _serial;
    final log = journal;
    if (!_current || log == null) return;
    try {
      final info = await log.summary();
      final permission = await log.permission(identity.sessionId);
      _check(serial);
      summary = info;
      granted = permission.granted;
      if (permission.revoking) {
        if (issue != _incompletePause) {
          issue = info.enabled ? _incompletePause : _unconfirmed;
        }
      } else if (info.enabled && !granted) {
        issue = SyncFailure.unauthorized;
      }
      if (start) {
        _schedule(const Duration(seconds: 1));
      } else if (info.pending > 0 && info.conflicts == 0 && _failures == 0) {
        _schedule(const Duration(seconds: 8), expedite: true);
      }
    } catch (e) {
      if (serial == _serial && _current) issue = _problem(e);
    }
    _notify();
  }

  void _schedule(Duration delay, {bool expedite = false}) {
    if (!_current || !_foreground || !active || !canRetry) return;
    // Frequent progress and lookup writes can bring a 90s poll forward once.
    // They must not keep resetting its countdown while someone is reading.
    if (expedite && _poll?.isActive == true && _pendingPoll) return;
    _poll?.cancel();
    _pendingPoll = delay <= const Duration(seconds: 8);
    _poll = Timer(delay, () => unawaited(sync()));
  }

  void foreground(bool value) {
    if (!_alive || value == _foreground) return;
    _foreground = value;
    if (!value) {
      _poll?.cancel();
      if (busy && _syncing) {
        _stop();
        _notify();
      }
    } else {
      _schedule(const Duration(seconds: 1));
    }
  }

  bool _syncing = false;
  int _begin({bool syncing = false, bool inspecting = false}) {
    if (!_current || busy) throw SyncFailure.stopped;
    busy = true;
    _syncing = syncing;
    _poll?.cancel();
    _debounce?.cancel();
    if (!inspecting) issue = null;
    final serial = ++_serial;
    _notify();
    return serial;
  }

  void _cancelRequest() {
    final engine = _engine;
    if (engine != null) {
      engine.close();
    } else {
      _remote?.close();
    }
    _engine = null;
    _remote = null;
  }

  void _stop() {
    _serial++;
    _cancelRequest();
    _poll?.cancel();
    _debounce?.cancel();
    busy = false;
    _syncing = false;
  }

  Future<void> _end(int serial, {bool schedule = true}) async {
    if (!_current || _serial != serial) return;
    _cancelRequest();
    busy = false;
    _syncing = false;
    await refreshLocal();
    if (!_current || _serial != serial) return;
    if (schedule && active) {
      final delay = issue == null
          ? (summary!.pending > 0 && summary!.conflicts == 0 ? 8 : 90)
          : [20, 60, 180, 300][_failures.clamp(1, 4) - 1];
      _schedule(Duration(seconds: delay));
    }
    _notify();
  }

  Future<void> sync() async {
    if (!_current || busy || !_foreground || !active || journal == null) return;
    final serial = _begin(syncing: true);
    final log = journal!;
    try {
      log.dictionary = await dictionary();
      _check(serial);
      final api = _remote = remoteFactory();
      final engine = _engine = SyncEngine(
        journal: log,
        remote: api,
        sessionId: identity.sessionId,
      );
      final info = await engine.run();
      _check(serial);
      summary = info;
      _failures = 0;
    } catch (e) {
      if (_current && serial == _serial) {
        issue = _problem(e);
        _failures++;
        if (issue == SyncFailure.changed || issue?.code == 'scope_disabled') {
          try {
            await log.pause();
          } catch (_) {
            // Keep the non-retryable error. The service has revoked this grant.
          }
        }
      }
    } finally {
      await _end(serial);
    }
  }

  Future<void> resolve(
    LearningConflict conflict, {
    required bool keepLocal,
  }) async {
    final serial = _begin();
    try {
      if (journal == null) throw SyncFailure.stopped;
      await journal!.resolve(conflict, keepLocal: keepLocal);
    } catch (e) {
      throw _problem(e);
    } finally {
      await _end(serial);
    }
    if (_current && active) await sync();
  }

  @override
  void dispose() {
    _alive = false;
    _stop();
    unawaited(_mutations?.cancel());
    super.dispose();
  }
}

final learningRemoteFactoryProvider =
    Provider<RemoteFactory Function(LearningIdentity)>(
      (ref) =>
          (identity) =>
              () => SyncApi(
                baseUrl: identity.origin,
                owner: identity.userId,
                sessionId: identity.sessionId,
                session: (refresh) => ref
                    .read(authControllerProvider.notifier)
                    .verifiedSession(forceRefresh: refresh),
              ),
    );

final learningControllerProvider = Provider<LearningController?>((ref) {
  final identity = ref.watch(learningIdentityProvider);
  if (identity == null ||
      ref.watch(authControllerProvider.select((s) => s.isBusy))) {
    return null;
  }
  final profile = ref.watch(activeProfileProvider);
  final db = ref.watch(appDatabaseProvider);
  if (profile != null && profile != identity.owner) {
    throw SyncFailure.unauthorized;
  }
  final runtime = LearningController(
    db: db,
    profiles: ref.watch(learningProfilesProvider),
    identity: identity,
    remoteFactory: ref.watch(learningRemoteFactoryProvider)(identity),
    activate: ref.read(activeProfileProvider.notifier).activate,
    isCurrent: () =>
        ref.mounted &&
        ref.read(learningIdentityProvider) == identity &&
        ref.read(activeProfileProvider) == profile &&
        !ref.read(authControllerProvider).isBusy,
    dictionary: () async {
      try {
        final lexicon = await ref.read(lexiconDataSourceProvider.future);
        return (lemma) => lexicon.lookup(lemma)?.fullZh ?? '';
      } catch (_) {
        return (_) => '';
      }
    },
  );
  ref.onDispose(runtime.dispose);
  return runtime;
});
