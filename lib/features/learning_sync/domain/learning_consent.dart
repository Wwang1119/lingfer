part of 'learning_controller.dart';

/// Only the controller that issued the most recent preview can consume it.
/// Two different accounts can have exactly the same counts and generation.
class SyncPreview {
  const SyncPreview._({
    required this.counts,
    required this.generation,
    required this.newProfile,
    required this.reset,
  });

  final LearningCounts counts;
  final String? generation;
  final bool newProfile;
  final bool reset;
}

extension LearningConsent on LearningController {
  Future<SyncPreview> preview() async {
    final serial = _begin(inspecting: true);
    _lastPreview = null;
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
        return _lastPreview = SyncPreview._(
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
    if (!identical(_lastPreview, preview) ||
        copyGuest && (!preview.newProfile || journal != null)) {
      throw const SyncFailure('stale_preview', '同步设置已更新，请重新核对本机资料。');
    }
    if (preview.reset && !confirmReset) throw SyncFailure.changed;
    final serial = _begin();
    _lastPreview = null;
    final first = journal == null;
    var staging = false;
    try {
      if (first && profiles.exists(identity.owner) == preview.newProfile) {
        throw SyncFailure.stopped;
      }
      try {
        // A failed reduction of scope cannot resume the previous broader
        // authorization. Consent has to be given again after an interruption.
        granted = false;
        if (!first) await journal!.pause(revokeSession: identity.sessionId);
        _check(serial);
        final api = _remote = remoteFactory();
        final grant = await api.enable(preview.generation, options);
        _check(serial);
        if (first) {
          await profiles.prepare(
            guest: db,
            owner: identity.owner,
            copyGuest: copyGuest,
            check: () => _check(serial),
          );
          _check(serial);
          staging = true;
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
        _check(serial);
        issue = await _withdraw(serial, staged: staging);
        if (issue != null) throw issue!;
        rethrow;
      }
    } catch (e) {
      throw _problem(e);
    } finally {
      await _end(serial);
    }
    if (_current) await sync();
  }

  /// The first activation can fail after writing a profile but before
  /// switching away from the guest database. Revoke that exact grant too.
  Future<SyncFailure?> _withdraw(int serial, {bool staged = false}) async {
    AppDatabase? prepared;
    var saved = true;
    try {
      try {
        if (staged && journal == null && profiles.exists(identity.owner)) {
          prepared = profiles.open(identity.owner);
        }
        final log = (prepared?.learningChanges as LearningJournal?) ?? journal;
        await log?.pause(revokeSession: identity.sessionId);
      } catch (_) {
        saved = false;
      }
      _check(serial);
      try {
        final api = _remote ??= remoteFactory();
        await api.disable();
        _check(serial);
        final log = (prepared?.learningChanges as LearningJournal?) ?? journal;
        if (saved) await log?.confirmRevocation(identity.sessionId);
      } catch (_) {
        _check(serial);
        if (saved) return LearningController._unconfirmed;
      }
      return saved ? null : LearningController._incompletePause;
    } finally {
      await prepared?.close();
    }
  }

  Future<void> pause() async {
    if (!_current || (journal == null && !canRetryPause) || busy && !_syncing) {
      return;
    }
    _lastPreview = null;
    granted = false;
    _stop();
    final serial = _begin();
    try {
      final failure = await _withdraw(serial, staged: journal == null);
      _check(serial);
      issue = failure;
    } catch (e) {
      if (_current && _serial == serial) issue = _problem(e);
    } finally {
      await _end(serial, schedule: false);
    }
  }

  Future<void> erase(String generation) async {
    if (!_current || busy && !_syncing) throw SyncFailure.stopped;
    _lastPreview = null;
    granted = false;
    _stop();
    final serial = _begin();
    try {
      await journal?.pause(revokeSession: identity.sessionId);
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
}
