import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import '../domain/lexicon_models.dart';

/// Read-only SQLite repository wrapping `assets/lexicon/lexicon.db` (`T2.3`).
class SqliteLexiconRepository implements LexiconDataSource {
  SqliteLexiconRepository._({
    required Database db,
    required Set<String> stopwords,
  }) : _db = db,
       _stopwords = stopwords,
       _lookupStmt = db.prepare(
         'SELECT word, phonetic, level, frq, short_zh, full_zh FROM words WHERE word = ? LIMIT 1;',
       ),
       _lemmaStmt = db.prepare(
         'SELECT lemma FROM forms WHERE form = ? LIMIT 1;',
       ),
       _sampleStmt = db.prepare(
         "SELECT word, phonetic, level, frq, short_zh, full_zh "
         "FROM words WHERE level BETWEEN ? AND ? AND short_zh != '' "
         "AND frq BETWEEN 800 AND 22000 LIMIT ?;",
       );

  factory SqliteLexiconRepository.openFile({
    required String dbPath,
    Set<String> stopwords = const <String>{},
  }) {
    final db = sqlite3.open(dbPath, mode: OpenMode.readOnly);
    return SqliteLexiconRepository._(db: db, stopwords: stopwords);
  }

  static Future<SqliteLexiconRepository> openFromAssets() async {
    final supportDir = await getApplicationSupportDirectory();
    final lexiconDir = Directory(p.join(supportDir.path, 'LingferV2'));
    await lexiconDir.create(recursive: true);
    final targetFile = File(p.join(lexiconDir.path, 'lexicon_v2.db'));

    if (!targetFile.existsSync() || targetFile.lengthSync() < 1024) {
      final data = await rootBundle.load('assets/lexicon/lexicon.db');
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      await targetFile.writeAsBytes(bytes, flush: true);
    }

    final rawStopwords = await rootBundle.loadString(
      'assets/lexicon/stopwords.txt',
    );
    final stopwords = rawStopwords
        .split('\n')
        .map((s) => s.trim().toLowerCase())
        .where((s) => s.isNotEmpty)
        .toSet();

    return SqliteLexiconRepository.openFile(
      dbPath: targetFile.path,
      stopwords: stopwords,
    );
  }

  final Database _db;
  final Set<String> _stopwords;
  final PreparedStatement _lookupStmt;
  final PreparedStatement _lemmaStmt;
  final PreparedStatement _sampleStmt;
  final Map<String, LexiconEntry?> _entryCache = <String, LexiconEntry?>{};
  final Map<String, String?> _lemmaCache = <String, String?>{};

  @override
  Set<String> get stopwords => _stopwords;

  @override
  LexiconEntry? lookup(String word) {
    final key = word.toLowerCase().trim();
    if (key.isEmpty) {
      return null;
    }
    if (_entryCache.containsKey(key)) {
      return _entryCache[key];
    }
    if (_entryCache.length >= 8192) _entryCache.clear();
    final rows = _lookupStmt.select(<Object?>[key]);
    if (rows.isEmpty) {
      _entryCache[key] = null;
      return null;
    }
    final row = rows.first;
    final entry = LexiconEntry(
      word: row['word'] as String,
      phonetic: row['phonetic'] as String,
      level: row['level'] as int,
      frq: row['frq'] as int,
      shortZh: row['short_zh'] as String,
      fullZh: row['full_zh'] as String,
    );
    _entryCache[key] = entry;
    return entry;
  }

  @override
  String? lemmaOf(String form) {
    final key = form.toLowerCase().trim();
    if (key.isEmpty) {
      return null;
    }
    if (_lemmaCache.containsKey(key)) {
      return _lemmaCache[key];
    }
    final rows = _lemmaStmt.select(<Object?>[key]);
    final lemma = rows.isEmpty ? null : rows.first['lemma'] as String;
    if (_lemmaCache.length > 8192) {
      _lemmaCache.clear();
    }
    _lemmaCache[key] = lemma;
    return lemma;
  }

  @override
  Set<String> baseLemmasFor(Iterable<String> forms) {
    final found = <String>{};
    final missing = <String>{};
    for (final form in forms) {
      final key = form.toLowerCase().trim();
      if (key.isEmpty) continue;
      if (_lemmaCache.containsKey(key)) {
        final hit = _lemmaCache[key];
        if (hit != null) found.add(hit);
      } else {
        missing.add(key);
      }
    }
    final entries = missing.toList(growable: false);
    const limit = 400;
    for (var i = 0; i < entries.length; i += limit) {
      final batch = entries.sublist(i, (i + limit).clamp(0, entries.length));
      final markers = List.filled(batch.length, '?').join(',');
      final rows = _db.select(
        'SELECT form, lemma FROM forms WHERE form IN ($markers)',
        batch,
      );
      if (_lemmaCache.length + batch.length > 8192) _lemmaCache.clear();
      for (final form in batch) {
        _lemmaCache[form] = null;
      }
      for (final row in rows) {
        final lemma = row['lemma'] as String;
        _lemmaCache[row['form'] as String] = lemma;
        found.add(lemma);
      }
    }
    return found;
  }

  @override
  List<LexiconEntry> sampleByLevel({required int targetLevel, int limit = 80}) {
    final lo = (targetLevel - 1).clamp(1, 8);
    final hi = (targetLevel + 1).clamp(1, 8);
    final rows = _sampleStmt.select(<Object?>[lo, hi, limit]);
    return rows
        .map(
          (row) => LexiconEntry(
            word: row['word'] as String,
            phonetic: row['phonetic'] as String,
            level: row['level'] as int,
            frq: row['frq'] as int,
            shortZh: row['short_zh'] as String,
            fullZh: row['full_zh'] as String,
          ),
        )
        .toList(growable: false);
  }

  void close() {
    _lookupStmt.close();
    _lemmaStmt.close();
    _sampleStmt.close();
    _db.close();
  }
}

/// In-memory lexicon implementation used before SQLite finishes loading or in unit tests.
class InMemoryLexiconDataSource implements LexiconDataSource {
  InMemoryLexiconDataSource({
    Map<String, LexiconEntry>? entries,
    Map<String, String>? forms,
    Set<String>? stopwords,
  }) : _entries = entries ?? <String, LexiconEntry>{},
       _forms = forms ?? <String, String>{},
       _stopwords = stopwords ?? const <String>{};

  final Map<String, LexiconEntry> _entries;
  final Map<String, String> _forms;
  final Set<String> _stopwords;

  @override
  Set<String> get stopwords => _stopwords;

  @override
  LexiconEntry? lookup(String word) => _entries[word.toLowerCase().trim()];

  @override
  String? lemmaOf(String form) => _forms[form.toLowerCase().trim()];

  @override
  Set<String> baseLemmasFor(Iterable<String> forms) =>
      forms.map(lemmaOf).whereType<String>().toSet();

  @override
  List<LexiconEntry> sampleByLevel({required int targetLevel, int limit = 80}) {
    final lo = (targetLevel - 1).clamp(1, 8);
    final hi = (targetLevel + 1).clamp(1, 8);
    return _entries.values
        .where((e) => e.level >= lo && e.level <= hi && e.shortZh.isNotEmpty)
        .take(limit)
        .toList(growable: false);
  }
}

final lexiconDataSourceProvider = FutureProvider<LexiconDataSource>((
  ref,
) async {
  final repo = await SqliteLexiconRepository.openFromAssets();
  ref.onDispose(repo.close);
  return repo;
});
