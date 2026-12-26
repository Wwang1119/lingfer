import 'dart:async';
import 'dart:io';

import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/features/learning_sync/data/learning_profiles.dart';
import 'package:lingfer/features/learning_sync/data/sync_api.dart';
import 'package:lingfer/features/learning_sync/domain/learning_controller.dart';
import 'package:lingfer/features/learning_sync/domain/sync_models.dart';

const sampleEpoch = '0123456789abcdef0123456789abcdef';
final sampleOwner = profileDigest('local', 'reader');

class SyncFixture implements LearningRemote {
  int requests = 0;
  bool closed = false;
  bool online = true;
  bool enabled = false;
  int disabled = 0;
  int pushes = 0;
  int sequence = 0;
  String? generation;
  SyncOptions options = const SyncOptions();
  Completer<void>? waiting;
  final sent = Completer<void>();
  final device = 'local-session';

  LearningController controller(
    AppDatabase db,
    Directory root, {
    String? session,
    bool Function()? current,
    Future<void> Function(String)? activate,
    bool foreground = true,
  }) {
    return LearningController(
      db: db,
      identity: (
        origin: 'local',
        owner: sampleOwner,
        userId: 'reader',
        sessionId: session ?? device,
      ),
      profiles: LearningProfiles(root),
      remoteFactory: () => this,
      activate: activate ?? (_) async {},
      dictionary: () async =>
          (_) => '',
      isCurrent: current ?? () => true,
      foreground: foreground,
    );
  }

  @override
  void close() {
    closed = true;
  }

  @override
  Future<SyncGrant> status() async {
    requests++;
    if (!online) throw const SyncFailure('offline', '等待联网');
    return SyncGrant(
      generation: generation,
      enabled: enabled,
      options: options,
    );
  }

  @override
  Future<SyncGrant> enable(String? generation, SyncOptions options) async {
    if (generation != this.generation) throw SyncFailure.changed;
    enabled = true;
    this.generation ??= sampleEpoch;
    this.options = options;
    return status();
  }

  @override
  Future<void> disable() async {
    disabled++;
    if (!online) throw const SyncFailure('offline', '等待联网');
    enabled = false;
  }

  @override
  Future<String> erase(String generation) async {
    if (generation != this.generation) throw SyncFailure.changed;
    enabled = false;
    this.generation = 'f' * 32;
    return this.generation!;
  }

  @override
  Future<List<SyncAck>> push(
    String generation,
    List<SyncOperation> operations,
  ) async {
    if (generation != this.generation || !enabled) throw SyncFailure.stopped;
    pushes++;
    if (!sent.isCompleted) sent.complete();
    await waiting?.future;
    return [
      for (final op in operations)
        SyncAck(op, 'applied', op.base + 1, ++sequence, null),
    ];
  }

  @override
  Future<SyncPage> pull(String generation, String cursor) async => (
    cursor: '$generation.$sequence',
    more: false,
    changes: const <SyncSnapshot>[],
  );
}
