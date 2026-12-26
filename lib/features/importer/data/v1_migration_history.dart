import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show Variable;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../../core/db/app_database.dart';
import 'v1_migration_models.dart';

/// Optional, local upgrade log. Unlike a preferences flag it travels with the
/// SQLite snapshot that actually received the data. A preference-only restore
/// onto a fresh database therefore cannot masquerade as a successful insert.
///
/// The key is a digest. Values only contain local IDs, never sentences, book
/// names, user paths or raw words. An empty value marks a completed word.
class V1MigrationHistory {
  const V1MigrationHistory._(this.db);
  final AppDatabase db;

  static Future<V1MigrationHistory> open(AppDatabase db) async {
    await db.customStatement('''
      CREATE TABLE IF NOT EXISTS v1_migration_history (
        source_digest TEXT PRIMARY KEY,
        local_id TEXT NOT NULL
      ) WITHOUT ROWID
    ''');
    return V1MigrationHistory._(db);
  }

  static final _completion = key(['migration', 'completed']);

  /// A backup of the database can be older than the preferences file.
  /// Old apps without a paired marker keep their original one-time behavior.
  Future<bool> needsRecovery(V1MigrationLedger ledger) async {
    final token = ledger.completionToken;
    if (token == null || await lookup(_completion) == token) return false;
    ledger.vocabMigrated = false;
    for (final source in ledger.succeededBooks.keys.toList()) {
      final id = ledger.succeededBooks[source]!;
      if (await db.booksDao.getBookById(id) == null) {
        ledger.succeededBooks.remove(source);
      }
    }
    // Keep the stale token until a successful run. A further interruption
    // must not let a previous "complete" flag hide the missing records.
    return true;
  }

  Future<void> seal(V1MigrationLedger ledger, SharedPreferences? prefs) async {
    if (prefs == null) return;
    final token = const Uuid().v4();
    await remember(_completion, token);
    ledger.completionToken = token;
    await ledger.save(prefs);
  }

  static String key(List<String> parts) =>
      sha256.convert(utf8.encode(jsonEncode(parts))).toString();

  Future<String?> lookup(String digest) async {
    final row = await db
        .customSelect(
          'SELECT local_id FROM v1_migration_history WHERE source_digest = ?',
          variables: [Variable.withString(digest)],
        )
        .getSingleOrNull();
    return row?.read<String>('local_id');
  }

  Future<void> remember(String digest, [String value = '']) =>
      db.customStatement(
        'INSERT OR REPLACE INTO v1_migration_history VALUES (?, ?)',
        [digest, value],
      );

  // Mobile containers can be renamed on upgrade. The path within an app
  // directory is stable. A bare filename alone is never an identity.
  static String source(String path) {
    final normalized = path.replaceAll(r'\', '/');
    for (final prefix in const [
      '/Lingfer/ImportedBooks/',
      '/Lingfer/ScanBooks/',
      '/Documents/',
    ]) {
      final i = normalized.lastIndexOf(prefix);
      if (i >= 0) return normalized.substring(i);
    }
    return normalized;
  }

  static String _bookKey(String path) => key(['book', source(path)]);

  Future<bool> completed(String path, V1MigrationLedger ledger) async {
    final id = await lookup(_bookKey(path));
    if (id == null) return false;
    // If a book still exists but lacks its text, keep the normal verification
    // and retry path. A deleted book was successfully imported in this DB.
    final book = await db.booksDao.getBookById(id);
    if (book != null && await db.readerDao.countParagraphsForBook(id) == 0) {
      return false;
    }
    if (book == null) {
      ledger.succeededBooks.remove(path);
    } else {
      ledger.succeededBooks[path] = id;
    }
    ledger.retryableFailures.remove(path);
    return true;
  }

  Future<void> recordBook(String path, V1MigrationLedger ledger) async {
    final id = ledger.succeededBooks[path];
    if (id != null && !ledger.retryableFailures.containsKey(path)) {
      await remember(_bookKey(path), id);
    }
  }
}
