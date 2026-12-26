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

typedef SyncPreview = ({
  LearningCounts counts,
  String? generation,
  bool newProfile,
  bool reset,
});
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
      final match = await log.matchesSession(identity.sessionId);
      final revoke =
          !info.enabled && await log.needsRevocation(identity.sessionId);
      _check(serial);
      summary = info;
      granted = match;
      if (info.enabled && !match) issue = SyncFailure.unauthorized;
      if (revoke) issue = _unconfirmed;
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

  Future<SyncPreview> preview() async {
    final serial = _begin(inspecting: true);
    try {
      final api = _remote = remoteFactory();
      final status = await api.status();
      _check(serial);
      final hasCopy = profiles.exists(identity.owner);
      final prepared = journal == null && hasCopy
          ? profiles.open(identity.owner)
          : null;
      try {
        final source = prepared ?? db;
        final counts = await LearningJournal.counts(source);
        final last = await (source.learningChanges as LearningJournal?)
            ?.summary();
        _check(serial);
        final old = last?.generation;
        if (journal != null &&
            last?.enabled == true &&
            granted &&
            (old != status.generation ||
                !status.enabled ||
                status.options != last!.options)) {
          issue = old != status.generation
              ? SyncFailure.changed
              : const SyncFailure('scope_disabled', '授权范围已变化，请重新确认同步内容。');
          await journal!.pause();
          _check(serial);
        }
        return (
          counts: counts,
          generation: status.generation,
          newProfile: !hasCopy && journal == null,
          reset: old != null && old != status.generation,
        );
      } finally {
        await prepared?.close();
      }
    } catch (e) {
      throw _problem(e);
    } finally {
      await _end(serial);
    }
  }

  Future<void> enable(
    SyncPreview preview,
    SyncOptions options, {
    required bool copyGuest,
    required bool confirmReset,
  }) async {
    final serial = _begin();
    try {
      if (preview.reset && !confirmReset) throw SyncFailure.changed;
      if (copyGuest && (!preview.newProfile || journal != null)) {
        throw SyncFailure.stopped;
      }
      final api = _remote = remoteFactory();
      final grant = await api.enable(preview.generation, options);
      _check(serial);
      try {
        final first = journal == null;
        if (first) {
          if (profiles.exists(identity.owner) == preview.newProfile) {
            throw SyncFailure.stopped;
          }
          await profiles.prepare(
            guest: db,
            owner: identity.owner,
            copyGuest: copyGuest,
            check: () => _check(serial),
          );
          _check(serial);
        }
        final target = first ? profiles.open(identity.owner) : db;
        try {
          final log = target.learningChanges! as LearningJournal;
          await log.configure(
            generation: grant.generation!,
            session: identity.sessionId,
            options: options,
            confirmReset: confirmReset,
          );
        } finally {
          if (first) await target.close();
        }
        _check(serial);
        if (first) await activate(identity.owner);
        _failures = 0;
      } catch (e) {
        // Do not leave an unrecorded remote permission on a failed local setup.
        if (_current && _serial == serial) {
          try {
            await api.disable();
          } catch (_) {}
          await journal?.pause();
        }
        rethrow;
      }
    } catch (e) {
      throw _problem(e);
    } finally {
      await _end(serial);
    }
    if (_current) await sync();
  }

  Future<void> pause() async {
    if (!_current || journal == null || busy && !_syncing) return;
    _stop();
    final serial = _begin();
    try {
      await journal!.pause(revokeSession: identity.sessionId);
      granted = false;
      _check(serial);
      final api = _remote = remoteFactory();
      try {
        await api.disable();
        _check(serial);
        await journal!.confirmRevocation(identity.sessionId);
      } catch (_) {
        throw _unconfirmed;
      }
    } catch (e) {
      if (_current && _serial == serial) issue = _problem(e);
    } finally {
      await _end(serial, schedule: false);
    }
  }

  Future<void> erase(String generation) async {
    if (!_current || busy && !_syncing) throw SyncFailure.stopped;
    _stop();
    final serial = _begin();
    try {
      await journal?.pause();
      granted = false;
      _check(serial);
      final api = _remote = remoteFactory();
      await api.erase(generation);
      _check(serial);
      await journal?.confirmRevocation(identity.sessionId);
      _check(serial);
      issue = const SyncFailure('erased', '云端副本已删除。其他设备需要重新确认，本机记录仍保留。');
    } catch (e) {
      throw _problem(e);
    } finally {
      await _end(serial, schedule: false);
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
