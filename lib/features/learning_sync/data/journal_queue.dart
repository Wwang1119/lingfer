part of 'learning_journal.dart';

extension JournalQueue on LearningJournal {
  Future<QueryRow?> _version(String key) =>
      _one('SELECT * FROM learning_versions WHERE object_key=?', [key]);
  Future<QueryRow?> _tail(String key) => _one(
    'SELECT * FROM learning_pending WHERE object_key=? ORDER BY ordinal DESC LIMIT 1',
    [key],
  );
  Future<SyncMap?> _latestPayload(String key) async {
    final previous = await _tail(key) ?? await _version(key);
    return _payload(previous?.readNullable<String>('payload'));
  }

  Future<void> _enqueue(
    String kind,
    String key,
    String action,
    SyncMap? body, {
    bool force = false,
  }) async {
    final tail = await _tail(key);
    final version = await _version(key);
    final previous = _payload(
      (tail ?? version)?.readNullable<String>('payload'),
    );
    if (!force && _same(previous, body)) return;
    if (action == 'review' && previous == null) action = 'put';
    // Only drafts which have never left the device may be coalesced. Even a
    // lost response makes the UUID, payload and base immutable until a receipt.
    if (tail != null &&
        tail.read<int>('sealed') == 0 &&
        ((kind == 'position' &&
                action == 'put' &&
                tail.read<String>('action') == 'put') ||
            (action == 'observe' &&
                tail.read<String>('action') == 'observe'))) {
      await _write('UPDATE learning_pending SET payload=? WHERE op_id=?', [
        jsonEncode(body),
        tail.read<String>('op_id'),
      ]);
      return;
    }
    final base = tail == null ? version?.read<int>('revision') ?? 0 : -1;
    await _write(
      '''INSERT INTO learning_pending(op_id,kind,object_key,action,payload,base)
      VALUES(?,?,?,?,?,?)''',
      [
        _uuid.v4(),
        kind,
        key,
        action,
        body == null ? null : jsonEncode(body),
        base,
      ],
    );
  }

  SyncOperation _op(QueryRow row) => SyncOperation(
    id: row.read<String>('op_id'),
    kind: row.read<String>('kind'),
    key: row.read<String>('object_key'),
    base: row.read<int>('base'),
    action: row.read<String>('action'),
    payload: _payload(row.readNullable<String>('payload')),
  );

  Future<void> _checkActive(String generation) async {
    final state = await _state();
    if (state.read<int>('enabled') != 1) throw SyncFailure.stopped;
    if (state.readNullable<String>('generation') != generation) {
      throw SyncFailure.changed;
    }
  }

  Future<List<SyncOperation>> nextBatch(
    String generation,
  ) => db.transaction(() async {
    await _checkActive(generation);
    // A context may be edited while the parent's initial seed is still
    // waiting. Require a server-confirmed parent before sending its content.
    final rows = await _read('''
      SELECT * FROM learning_pending AS q WHERE base>=0 AND $_visible
        AND NOT EXISTS (SELECT 1 FROM learning_conflicts c WHERE c.object_key=q.object_key)
        AND (q.kind!='example' OR (
          NOT EXISTS (SELECT 1 FROM learning_pending p WHERE p.object_key=substr(q.object_key,1,instr(q.object_key,'@')-1))
          AND NOT EXISTS (SELECT 1 FROM learning_conflicts c WHERE c.object_key=substr(q.object_key,1,instr(q.object_key,'@')-1))
          AND (q.action='delete' OR EXISTS (
            SELECT 1 FROM learning_versions v
            WHERE v.object_key=substr(q.object_key,1,instr(q.object_key,'@')-1)
              AND v.kind='word' AND v.payload IS NOT NULL))
        ))
      ORDER BY ordinal LIMIT 32
    ''');
    final batch = <SyncOperation>[];
    var bytes = 0;
    for (final row in rows) {
      final op = _op(row);
      bytes += utf8.encode(jsonEncode(op.toJson())).length;
      if (bytes > 240 * 1024) break;
      if (!SyncKeys.valid(op.kind, op.key) ||
          (op.action == 'delete') != (op.payload == null) ||
          (op.payload != null && !validPayload(op.kind, op.key, op.payload!))) {
        throw SyncFailure.malformed;
      }
      batch.add(op);
      if (row.read<int>('sealed') == 0) {
        await _write('UPDATE learning_pending SET sealed=1 WHERE op_id=?', [
          op.id,
        ]);
      }
    }
    if (rows.isNotEmpty && batch.isEmpty) throw SyncFailure.malformed;
    return batch;
  });

  Future<void> _remember(
    String key,
    String kind,
    int revision,
    int sequence,
    SyncMap? payload,
  ) => _write(
    '''INSERT INTO learning_versions(object_key,kind,revision,sequence,payload)
      VALUES(?,?,?,?,?) ON CONFLICT(object_key) DO UPDATE SET revision=excluded.revision,
      sequence=excluded.sequence,payload=excluded.payload WHERE excluded.revision>=learning_versions.revision''',
    [
      key,
      kind,
      revision,
      sequence,
      payload == null ? null : jsonEncode(payload),
    ],
  );

  Future<void> _conflict(
    String key,
    String kind,
    String reason,
    SyncSnapshot? remote,
  ) => _write(
    '''INSERT OR REPLACE INTO learning_conflicts(object_key,kind,reason,snapshot)
      VALUES (?,?,?,?)''',
    [key, kind, reason, remote == null ? null : jsonEncode(remote.toJson())],
  );

  Future<void> acknowledge(
    String generation,
    List<SyncAck> outcomes,
  ) => db.transaction(() async {
    await _checkActive(generation);
    for (final ack in outcomes) {
      final op = ack.operation;
      final pending = await _one(
        'SELECT * FROM learning_pending WHERE op_id=? AND sealed=1',
        [op.id],
      );
      if (pending == null || _op(pending).key != op.key) {
        throw SyncFailure.malformed;
      }
      if (ack.status == 'conflict') {
        await _conflict(op.key, op.kind, op.action, ack.current);
        continue;
      }
      await _remember(op.key, op.kind, ack.revision, ack.sequence, op.payload);
      await _write('DELETE FROM learning_pending WHERE op_id=?', [op.id]);
      // An observation only merges study days. If another device changed
      // the word in the meantime, acknowledging the observation cannot give a
      // subsequent offline review permission to overwrite the newer schedule.
      final interveningChange =
          op.action == 'observe' &&
          ack.revision > op.base + (ack.status == 'applied' ? 1 : 0);
      final nextBase = interveningChange ? op.base : ack.revision;
      // Continue precisely the next dependent offline operation.
      await _write(
        '''UPDATE learning_pending SET base=? WHERE ordinal=(
        SELECT MIN(ordinal) FROM learning_pending WHERE object_key=? AND base=-1)''',
        [nextBase, op.key],
      );
      if (op.kind == 'word' &&
          (op.payload == null || op.payload!['state'] == 'known') &&
          op.action != 'observe' &&
          op.action != 'reset' &&
          await _tail(op.key) == null) {
        // The server tombstones attached examples at the same time.
        await _removeChildren(op.key);
      }
    }
  });

  Future<void> _removeChildren(String word) async {
    // Keep sequence and revision for replay checks, but forget removed text.
    await _write(
      'UPDATE learning_versions SET payload=NULL WHERE object_key>=? AND object_key<?',
      ['$word@', '${word}A'],
    );
    for (final table in ['pending', 'conflicts', 'links', 'deferred']) {
      await _write(
        "DELETE FROM learning_$table WHERE object_key>=? AND object_key<?",
        ['$word@', '${word}A'],
      );
    }
  }

  Future<void> finish(String generation, DateTime now) => db.transaction(
    () async {
      await _checkActive(generation);
      final result = await summary();
      if (result.pending == 0 && result.conflicts == 0 && result.skipped == 0) {
        await _write('UPDATE learning_state SET success=?', [_sec(now)]);
      }
    },
  );

  /// Explicit user export. No credentials, device keys, file paths or cache rows.
  Future<String> exportPending() => db.transaction(() async {
    final pending = await _read(
      'SELECT * FROM learning_pending ORDER BY ordinal',
    );
    final conflicts = await _read('SELECT * FROM learning_conflicts');
    return jsonEncode({
      'format': 'lingfer-learning-pending-v1',
      'operations': [for (final item in pending) _op(item).toJson()],
      'conflicts': [
        for (final row in conflicts)
          {
            'kind': row.read<String>('kind'),
            'key': row.read<String>('object_key'),
            'reason': row.read<String>('reason'),
            'snapshot': _payload(row.readNullable<String>('snapshot')),
          },
      ],
    });
  });
}
