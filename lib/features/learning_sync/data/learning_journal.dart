import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show mapEquals, listEquals;
import 'package:uuid/uuid.dart';

import '../../../core/books/catalog_epub_ids.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/vocab_dao.dart';
import '../../vocab/domain/vocab_profile_explainer.dart';
import '../domain/sync_models.dart';

part 'journal_capture.dart';
part 'journal_queue.dart';
part 'journal_apply.dart';
part 'journal_resolution.dart';
part 'journal_positions.dart';
part 'journal_export.dart';

const _schema = [
  '''CREATE TABLE IF NOT EXISTS learning_state (
    singleton INTEGER PRIMARY KEY CHECK(singleton=1),
    owner TEXT NOT NULL, generation TEXT, grant_hash TEXT,
    enabled INTEGER NOT NULL DEFAULT 0, examples INTEGER NOT NULL DEFAULT 0,
    positions INTEGER NOT NULL DEFAULT 0, cursor TEXT NOT NULL DEFAULT '',
    success INTEGER, version INTEGER NOT NULL DEFAULT 1)''',
  '''CREATE TABLE IF NOT EXISTS learning_revocation (
    singleton INTEGER PRIMARY KEY CHECK(singleton=1), session_hash TEXT NOT NULL)''',
  '''CREATE TABLE IF NOT EXISTS learning_pending (
    ordinal INTEGER PRIMARY KEY AUTOINCREMENT, op_id TEXT NOT NULL UNIQUE,
    kind TEXT NOT NULL, object_key TEXT NOT NULL, action TEXT NOT NULL, payload TEXT,
    base INTEGER NOT NULL, sealed INTEGER NOT NULL DEFAULT 0)''',
  '''CREATE INDEX IF NOT EXISTS learning_pending_key ON learning_pending(object_key,ordinal)''',
  '''CREATE TABLE IF NOT EXISTS learning_versions (
    object_key TEXT PRIMARY KEY, kind TEXT NOT NULL, revision INTEGER NOT NULL,
    sequence INTEGER NOT NULL, payload TEXT)''',
  '''CREATE TABLE IF NOT EXISTS learning_links (
    context_id TEXT PRIMARY KEY, vocab_id TEXT NOT NULL, object_key TEXT NOT NULL,
    source TEXT, paragraph INTEGER)''',
  '''CREATE INDEX IF NOT EXISTS learning_links_vocab ON learning_links(vocab_id)''',
  '''CREATE INDEX IF NOT EXISTS learning_links_key ON learning_links(object_key)''',
  '''CREATE TABLE IF NOT EXISTS learning_deferred (
    object_key TEXT PRIMARY KEY, snapshot TEXT NOT NULL)''',
  '''CREATE TABLE IF NOT EXISTS learning_conflicts (
    object_key TEXT PRIMARY KEY, kind TEXT NOT NULL, reason TEXT NOT NULL, snapshot TEXT)''',
  '''CREATE TABLE IF NOT EXISTS learning_seed (
    kind TEXT NOT NULL, local_id TEXT NOT NULL, PRIMARY KEY(kind,local_id))''',
  '''CREATE TABLE IF NOT EXISTS learning_skipped (
    kind TEXT NOT NULL, local_id TEXT NOT NULL, PRIMARY KEY(kind,local_id))''',
];

const _uuid = Uuid();
const _visible =
    "(kind='word' OR (kind='example' AND (SELECT examples FROM learning_state)=1) OR (kind='position' AND (SELECT positions FROM learning_state)=1))";

SyncMap? _payload(String? blob) =>
    blob == null ? null : jsonDecode(blob) as SyncMap;
int _sec(DateTime time) => time.millisecondsSinceEpoch ~/ 1000;
DateTime _local(Object? seconds) =>
    DateTime.fromMillisecondsSinceEpoch((seconds as int) * 1000);

bool _same(SyncMap? a, SyncMap? b) {
  if (a == null || b == null) return a == b;
  if (a.length != b.length) return false;
  for (final key in a.keys) {
    if (!b.containsKey(key)) return false;
    final left = a[key], right = b[key];
    if (left is List && right is List) {
      if (!listEquals(left, right)) return false;
    } else if (left is Map && right is Map) {
      if (!mapEquals(left, right)) return false;
    } else if (left != right) {
      return false;
    }
  }
  return true;
}

class LearningJournal implements LearningChanges {
  /// Install before the database's first query. Guest databases never install this.
  LearningJournal(this.db, this.owner, {this.dictionary}) {
    if (!SyncKeys.hash.hasMatch(owner) || db.learningChanges != null) {
      throw ArgumentError(
        'A fresh account database and a local profile digest are required.',
      );
    }
    db.learningChanges = this;
  }

  final AppDatabase db;
  final String owner;
  String Function(String)? dictionary;

  // Also stop this process when storage is completely unavailable.
  String? _pausing;

  @override
  Future<void> beforeOpen() async {
    for (final sql in _schema) {
      await db.customStatement(sql);
    }
    await _write(
      'INSERT OR IGNORE INTO learning_state(singleton,owner) VALUES (1,?)',
      [owner],
    );
    final state = await _state();
    if (state.read<String>('owner') != owner ||
        state.read<int>('version') != 1) {
      throw SyncFailure.unauthorized;
    }
  }

  Future<void> _write(String sql, [List<Object?> args = const []]) =>
      db.customStatement(sql, args);

  Future<List<QueryRow>> _read(String sql, [List<Object> args = const []]) => db
      .customSelect(
        sql,
        variables: [
          for (final arg in args)
            switch (arg) {
              int n => Variable.withInt(n),
              String s => Variable.withString(s),
              _ => throw ArgumentError('Unsupported argument'),
            },
        ],
      )
      .get();
  Future<QueryRow?> _one(String sql, [List<Object> args = const []]) async =>
      (await _read(sql, args)).firstOrNull;
  Future<QueryRow> _state() async =>
      (await _one('SELECT * FROM learning_state WHERE singleton=1'))!;
  SyncOptions _options(QueryRow row) => SyncOptions(
    examples: row.read<int>('examples') == 1,
    positions: row.read<int>('positions') == 1,
  );

  static Future<LearningCounts> counts(AppDatabase db) async {
    final row = await db.customSelect('''
      SELECT (SELECT COUNT(*) FROM (SELECT lemma FROM vocab_entries UNION SELECT lemma FROM known_words)) AS words,
      (SELECT COUNT(*) FROM review_states WHERE last_reviewed_at IS NOT NULL) AS reviews,
      (SELECT COUNT(*) FROM vocab_contexts WHERE TRIM(sentence)!='') AS examples,
      (SELECT COUNT(*) FROM books WHERE content_hash IS NOT NULL AND last_opened_at IS NOT NULL
          AND progress_paragraph_id IS NOT NULL) AS positions,
      (SELECT COUNT(*) FROM books) AS books
    ''').getSingle();
    return LearningCounts(
      words: row.read<int>('words'),
      reviews: row.read<int>('reviews'),
      examples: row.read<int>('examples'),
      positions: row.read<int>('positions'),
      books: row.read<int>('books'),
    );
  }

  Future<SyncSummary> summary() async {
    final row = (await _one('''
      SELECT *,
        (SELECT COUNT(*) FROM learning_pending WHERE $_visible) +
          (SELECT COUNT(*) FROM learning_seed WHERE $_visible) +
          (SELECT COUNT(*) FROM learning_deferred WHERE learning_state.examples=1) AS pending_count,
        (SELECT COUNT(*) FROM learning_pending WHERE NOT $_visible) AS held,
        (SELECT COUNT(*) FROM learning_skipped WHERE $_visible) AS skipped,
        (SELECT COUNT(*) FROM learning_conflicts WHERE reason!='position' AND $_visible) AS conflicts,
        (SELECT COUNT(*) FROM learning_conflicts WHERE reason='position' AND $_visible) AS suggestions
      FROM learning_state WHERE singleton=1
    '''))!;
    final last = row.readNullable<int>('success');
    return SyncSummary(
      generation: row.readNullable<String>('generation'),
      enabled: row.read<int>('enabled') == 1,
      options: _options(row),
      pending: row.read<int>('pending_count'),
      held: row.read<int>('held'),
      conflicts: row.read<int>('conflicts'),
      positions: row.read<int>('suggestions'),
      skipped: row.read<int>('skipped'),
      lastSuccess: last == null ? null : _local(last),
      cursor: row.read<String>('cursor'),
    );
  }

  Future<({bool granted, bool revoking})> permission(String session) async {
    final hash = syncDigest(session);
    final row = (await _one(
      '''
      SELECT enabled, grant_hash,
        EXISTS(SELECT 1 FROM learning_revocation WHERE session_hash=?) AS revoked
      FROM learning_state WHERE singleton=1
    ''',
      [hash],
    ))!;
    final revoking = _pausing == hash || row.read<int>('revoked') == 1;
    return (
      revoking: revoking,
      granted:
          !revoking &&
          row.read<int>('enabled') == 1 &&
          row.readNullable<String>('grant_hash') == hash,
    );
  }

  Future<bool> matchesSession(String session) async =>
      (await permission(session)).granted;

  /// Persist intent separately, before changing the grant. If the second
  /// write is interrupted, even a fresh process still sees the suspension.
  Future<void> pause({String? revokeSession}) async {
    if (revokeSession == null) {
      await _write('UPDATE learning_state SET enabled=0,grant_hash=NULL');
      return;
    }
    final hash = _pausing = syncDigest(revokeSession);
    try {
      await _write('INSERT OR REPLACE INTO learning_revocation VALUES(1,?)', [
        hash,
      ]);
    } finally {
      // Try this even if the marker failed. Either write blocks a restart.
      await _write('UPDATE learning_state SET enabled=0,grant_hash=NULL');
    }
  }

  Future<bool> needsRevocation(String session) async =>
      (await permission(session)).revoking;

  Future<void> confirmRevocation(String session) async {
    final hash = syncDigest(session);
    await _write(
      'DELETE FROM learning_revocation WHERE session_hash=? AND NOT EXISTS '
      '(SELECT 1 FROM learning_state WHERE enabled=1 AND grant_hash=?)',
      [hash, hash],
    );
    if (_pausing == hash) _pausing = null;
  }

  Future<void> configure({
    required String generation,
    required String session,
    required SyncOptions options,
    bool confirmReset = false,
  }) async {
    await db.transaction(() async {
      if (!SyncKeys.epoch.hasMatch(generation) || session.isEmpty) {
        throw SyncFailure.malformed;
      }
      final state = await _state();
      final prior = state.readNullable<String>('generation');
      final old = _options(state);
      if (prior != null && prior != generation && !confirmReset) {
        throw SyncFailure.changed;
      }
      final fresh = prior != generation;
      await _write('DELETE FROM learning_revocation');
      if (fresh) {
        // Explicitly confirmed re-merge seeds a new generation from current local rows.
        // A previous generation's operation IDs can never be sent to the new one.
        for (final table in [
          'pending',
          'versions',
          'links',
          'conflicts',
          'deferred',
          'seed',
          'skipped',
        ]) {
          await _write('DELETE FROM learning_$table');
        }
      }
      await _write(
        '''UPDATE learning_state SET generation=?,grant_hash=?,enabled=1,
      examples=?,positions=?,cursor=?,success=?''',
        [
          generation,
          syncDigest(session),
          options.examples ? 1 : 0,
          options.positions ? 1 : 0,
          fresh || options != old ? '' : state.read<String>('cursor'),
          fresh || options != old ? null : state.readNullable<int>('success'),
        ],
      );
      if (fresh) {
        await _write(
          """INSERT OR IGNORE INTO learning_seed
        SELECT 'word',lemma FROM vocab_entries UNION SELECT 'word',lemma FROM known_words""",
        );
      }
      if (options.examples && (fresh || !old.examples)) {
        await _write("""INSERT OR IGNORE INTO learning_seed
        SELECT 'example',id FROM vocab_entries""");
      }
      if (options.positions && (fresh || !old.positions)) {
        await _write(
          """INSERT OR IGNORE INTO learning_seed
        SELECT 'position',id FROM books WHERE content_hash IS NOT NULL
          AND last_opened_at IS NOT NULL AND progress_paragraph_id IS NOT NULL""",
        );
      }
    });
    _pausing = null;
  }

  /// Bounded local transactions keep large initial merges resumable.
  Future<int> captureBatch({int limit = 48}) => db.transaction(() async {
    final jobs = await _read(
      """SELECT kind,local_id FROM learning_seed
      WHERE $_visible ORDER BY CASE kind WHEN 'word' THEN 0 WHEN 'example' THEN 1 ELSE 2 END,
        rowid LIMIT ?""",
      [limit],
    );
    for (final row in jobs) {
      final kind = row.read<String>('kind'), id = row.read<String>('local_id');
      await _write('DELETE FROM learning_seed WHERE kind=? AND local_id=?', [
        kind,
        id,
      ]);
      switch (kind) {
        case 'word':
          await wordChanged(id, WordChange.save);
        case 'example':
          await examplesChanged(id);
        case 'position':
          await positionChanged(id);
      }
    }
    return jobs.length;
  });

  @override
  Future<void> wordChanged(String lemma, WordChange change) =>
      _captureWord(lemma, change);
  @override
  Future<void> examplesChanged(String vocabId) => _captureExamples(vocabId);
  @override
  Future<void> positionChanged(String bookId) => _capturePosition(bookId);
}
