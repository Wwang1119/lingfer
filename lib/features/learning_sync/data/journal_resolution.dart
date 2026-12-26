part of 'learning_journal.dart';

/// A stable cursor for paging. Replacing a remote snapshot changes its rowid.
typedef ConflictCursor = ({int group, String key});

class LearningConflict {
  const LearningConflict(
    this.key,
    this.kind,
    this.reason,
    this.remote,
    this.pending,
    this._localRevision,
  );
  final String key;
  final String kind;
  final String reason;
  final SyncSnapshot? remote;
  final int pending;
  final String _localRevision;
  ConflictCursor get cursor => (group: kind == 'word' ? 0 : 1, key: key);
  bool get removesCard =>
      kind == 'word' &&
      (remote?.payload == null || remote?.payload?['state'] == 'known');
  bool get review =>
      reason == 'review' && !removesCard && remote?.payload?['review'] != null;
}

extension JournalResolution on LearningJournal {
  Future<List<LearningConflict>> conflicts({
    int limit = 40,
    ConflictCursor? after,
  }) async {
    const priority = "CASE WHEN c.kind='word' THEN 0 ELSE 1 END";
    const seek = 'AND ($priority, c.object_key) > (?, ?)';
    final rows = await _read(
      '''SELECT c.*, (SELECT COUNT(*) FROM learning_pending p
      WHERE p.object_key=c.object_key) AS pending FROM learning_conflicts c WHERE $_visible
      AND (c.kind!='example' OR NOT EXISTS (
        SELECT 1 FROM learning_conflicts parent
        WHERE parent.object_key=substr(c.object_key,1,instr(c.object_key,'@')-1)
      ))
      ${after == null ? '' : seek}
      ORDER BY $priority, c.object_key LIMIT ?''',
      [
        if (after != null) ...[after.group, after.key],
        limit,
      ],
    );
    return [
      for (final row in rows)
        LearningConflict(
          row.read<String>('object_key'),
          row.read<String>('kind'),
          row.read<String>('reason'),
          _snapshot(row),
          row.read<int>('pending'),
          await _localRevision(
            row.read<String>('object_key'),
            row.read<String>('kind'),
          ),
        ),
    ];
  }

  Future<SyncMap?> localPosition(LearningConflict item) async {
    if (item.kind != 'position' || !_options(await _state()).positions) {
      return null;
    }
    final book = await _book(item.key);
    return book == null ? null : _positionPayload(book);
  }

  Future<String?> localExample(LearningConflict item) async {
    if (item.kind != 'example' || !_options(await _state()).examples) {
      return null;
    }
    return (await _latestPayload(item.key))?['sentence'] as String?;
  }

  // An edit to a local-only example does not necessarily enqueue anything.
  // Bind the decision to the actual card in addition to the cloud revision.
  // This short-lived digest stays in memory and never enters a sync payload.
  Future<String> _localRevision(String key, String kind) async {
    final current = await _state();
    final record = <Object?>[
      current.readNullable<String>('generation'),
      await _latestPayload(key),
    ];
    if (kind == 'word') {
      final lemma = key.substring(3);
      final local = await db.vocabDao.getVocabWithSourceByLemma(lemma);
      final known = await (db.select(
        db.knownWords,
      )..where((t) => t.lemma.equals(lemma))).getSingleOrNull();
      record.addAll([
        local?.entry.toJson(),
        local?.reviewState?.toJson(),
        known?.toJson(),
        if (local != null)
          for (final c in local.contexts) c.toJson(),
      ]);
    } else if (kind == 'position') {
      final book = await _book(key);
      record.add(book == null ? null : await _positionPayload(book));
    } else if (kind == 'example') {
      final link = await _one(
        'SELECT context_id FROM learning_links WHERE object_key=? LIMIT 1',
        [key],
      );
      if (link != null) {
        final row =
            await (db.select(db.vocabContexts)
                  ..where((c) => c.id.equals(link.read<String>('context_id'))))
                .getSingleOrNull();
        record.add(row?.toJson());
      }
    }
    return syncDigest(jsonEncode(record));
  }

  SyncSnapshot? _snapshot(QueryRow row) {
    final raw = row.readNullable<String>('snapshot');
    if (raw == null) return null;
    final snapshot = SyncSnapshot.parse(jsonDecode(raw));
    if (row.data['object_key'] != null &&
            snapshot.key != row.data['object_key'] ||
        row.data['kind'] != null && snapshot.kind != row.data['kind']) {
      throw SyncFailure.malformed;
    }
    return snapshot;
  }

  /// Resolve against exactly the snapshot that was displayed. A different
  /// revision appearing while this dialog is open requires a fresh decision.
  Future<void> resolve(
    LearningConflict item, {
    required bool keepLocal,
  }) => db.transaction(() async {
    final row = await _one(
      'SELECT * FROM learning_conflicts WHERE object_key=?',
      [item.key],
    );
    if (row == null ||
        _snapshot(row)?.revision != item.remote?.revision ||
        row.read<String>('reason') != item.reason ||
        !_options(await _state()).allows(item.kind) ||
        item._localRevision != await _localRevision(item.key, item.kind)) {
      throw const SyncFailure('conflict_changed', '记录已更新，重新检查后再选择。');
    }
    final remote = _snapshot(row);
    final key = item.key;
    if (item.kind == 'example' &&
        await _one('SELECT 1 FROM learning_conflicts WHERE object_key=?', [
              key.split('@').first,
            ]) !=
            null) {
      throw const SyncFailure('parent_conflict', '请先处理对应词条，再检查例句。');
    }
    final tail = await _tail(key);
    final count = await _one(
      'SELECT COUNT(*) AS n FROM learning_pending WHERE object_key=?',
      [key],
    );
    if (count!.read<int>('n') != item.pending) throw SyncFailure.stopped;
    if (keepLocal && item.review) {
      throw const SyncFailure('review', '同一轮复习只能计入一次，请采用已确认的复习计划。');
    }
    var local = await _latestPayload(key);
    if (item.kind == 'position' && keepLocal) {
      final book = await _book(key);
      local = book == null ? null : await _positionPayload(book);
      if (local == null) {
        throw const SyncFailure('missing', '请先导入相同版本的文件并在本机阅读。');
      }
    }
    if (!keepLocal && remote == null && item.kind != 'example') {
      throw SyncFailure.malformed;
    }
    await _write('DELETE FROM learning_conflicts WHERE object_key=?', [key]);
    await _write('DELETE FROM learning_pending WHERE object_key=?', [key]);
    if (remote != null) {
      await _remember(
        key,
        item.kind,
        remote.revision,
        remote.sequence,
        remote.payload,
      );
    }
    if (keepLocal) {
      if (tail == null && item.kind == 'word') {
        await _captureWord(key.substring(3), WordChange.save, resolve: true);
      } else {
        await _enqueue(
          item.kind,
          key,
          local == null ? 'delete' : 'resolve',
          local,
          force: true,
        );
      }
    } else if (remote != null) {
      await _apply(remote);
    } else {
      await _applyExample(
        SyncSnapshot(
          kind: 'example',
          key: key,
          revision: 0,
          sequence: 0,
          action: 'delete',
          payload: null,
        ),
      );
    }
  });
}
