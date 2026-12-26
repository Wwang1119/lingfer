import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

import '../books/catalog_editions.dart';
import 'books_dao.dart';
import 'learning_changes.dart';
import 'reader_dao.dart';
import 'tables.dart';
import 'vocab_dao.dart';

export 'learning_changes.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: <Type>[
    Books,
    Chapters,
    Paragraphs,
    KnownWords,
    VocabEntries,
    VocabContexts,
    VocabProfiles,
    ReviewStates,
    AiCache,
    Highlights,
    ReadingBookmarks,
  ],
  daos: <Type>[BooksDao, ReaderDao, VocabDao],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _openConnection());

  // Installed before the first query only for an isolated account database.
  LearningChanges? learningChanges;

  factory AppDatabase.inMemory() {
    return AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
  }

  @override
  int get schemaVersion => 6;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    beforeOpen: (_) async {
      await learningChanges?.beforeOpen();
    },
    onCreate: (Migrator m) async {
      await m.createAll();
      await _createIndexes();
    },
    onUpgrade: (Migrator m, int from, int to) async {
      await transaction(() async {
        if (from < 2) {
          await m.addColumn(vocabEntries, vocabEntries.status);
          await m.addColumn(vocabEntries, vocabEntries.masteredAt);
          await m.addColumn(books, books.contentHash);
          await customStatement('''
                UPDATE vocab_entries
                SET status = 'mastered',
                    mastered_at = COALESCE(mastered_at, CAST(strftime('%s','now') AS INTEGER))
                WHERE lemma IN (SELECT lemma FROM known_words);
              ''');
        }
        if (from < 3) {
          await m.addColumn(books, books.readingMode);
          await m.addColumn(books, books.showInlineZh);
        }
        if (from < 4) {
          await m.addColumn(vocabEntries, vocabEntries.senseSource);
          await m.createTable(vocabContexts);
          await customStatement('''
                UPDATE vocab_entries
                SET sense_source = CASE
                  WHEN TRIM(context_sense) != '' THEN 'ai'
                  WHEN TRIM(dict_sense) != '' THEN 'dictionary'
                  ELSE 'none'
                END
                WHERE sense_source = 'none';
              ''');
          await customStatement('''
                INSERT OR IGNORE INTO vocab_contexts (
                  id,
                  vocab_id,
                  surface,
                  sentence,
                  book_id,
                  book_title_snapshot,
                  paragraph_id,
                  context_sense,
                  sense_source,
                  is_primary,
                  created_at
                )
                SELECT
                  'ctx_' || ve.id,
                  ve.id,
                  ve.surface,
                  ve.sentence,
                  ve.book_id,
                  COALESCE((SELECT b.title FROM books b WHERE b.id = ve.book_id), ''),
                  ve.paragraph_id,
                  ve.context_sense,
                  ve.sense_source,
                  1,
                  ve.created_at
                FROM vocab_entries ve
                WHERE TRIM(ve.sentence) != ''
                   OR TRIM(ve.book_id) != ''
                   OR TRIM(ve.paragraph_id) != '';
              ''');
        }
        if (from < 5) {
          await m.createTable(vocabProfiles);
          await customStatement('''
                INSERT OR REPLACE INTO vocab_profiles (
                  profile_id, language, lemma, surface, legacy_vocab_id,
                  last_book_id, last_book_title, user_state, last_action,
                  state_source, state_updated_at, recent_lookup_days,
                  last_lookup_day, last_review_outcome, last_reviewed_at,
                  recent_first_attempt_lapses, rule_version, revision
                )
                SELECT
                  'local',
                  'en',
                  LOWER(TRIM(ve.lemma)),
                  ve.surface,
                  ve.id,
                  ve.book_id,
                  COALESCE(
                    (SELECT vc.book_title_snapshot FROM vocab_contexts vc
                     WHERE vc.vocab_id = ve.id AND vc.is_primary = 1 LIMIT 1),
                    (SELECT b.title FROM books b WHERE b.id = ve.book_id),
                    ''
                  ),
                  CASE WHEN ve.status = 'mastered' THEN 'mastered' ELSE 'saved' END,
                  CASE WHEN ve.status = 'mastered' THEN 'known' ELSE 'save' END,
                  'unknown',
                  COALESCE(ve.mastered_at, ve.created_at),
                  '',
                  '',
                  CASE
                    WHEN rs.last_reviewed_at IS NOT NULL AND rs.repetitions > 0 THEN 'remembered'
                    WHEN rs.last_reviewed_at IS NOT NULL AND rs.repetitions = 0 THEN 'forgot'
                    ELSE 'none'
                  END,
                  rs.last_reviewed_at,
                  0,
                  1,
                  1
                FROM vocab_entries ve
                LEFT JOIN review_states rs ON rs.vocab_id = ve.id
                WHERE TRIM(ve.lemma) != '';
              ''');
          await customStatement('''
                INSERT OR IGNORE INTO vocab_profiles (
                  profile_id, language, lemma, surface, legacy_vocab_id,
                  last_book_id, last_book_title, user_state, last_action,
                  state_source, state_updated_at, recent_lookup_days,
                  last_lookup_day, last_review_outcome, last_reviewed_at,
                  recent_first_attempt_lapses, rule_version, revision
                )
                SELECT
                  'local', 'en', LOWER(TRIM(kw.lemma)), LOWER(TRIM(kw.lemma)),
                  NULL, '', '', 'known', 'known', 'unknown', kw.marked_at,
                  '', '', 'none', NULL, 0, 1, 1
                FROM known_words kw
                WHERE TRIM(kw.lemma) != '';
              ''');
        }
        if (from < 6) {
          await m.addColumn(books, books.progressOffset);
          await m.addColumn(books, books.progressPdfPage);
          await m.addColumn(books, books.progressPdfFraction);
          await m.addColumn(books, books.horizontalPaging);
          await m.addColumn(paragraphs, paragraphs.sourcePdfPage);
          await m.createTable(readingBookmarks);
          for (final entry in previousEditions.entries) {
            final edition = entry.value;
            await (update(books)..where(
                  (b) =>
                      b.sourceType.equals('catalog') &
                      b.contentHash.equals(entry.key) &
                      b.title.equals(edition.previous),
                ))
                .write(BooksCompanion(title: Value(edition.corrected)));
          }
        }
        await _createIndexes();
      });
    },
  );

  Future<void> _createIndexes() async {
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_bookmarks_book ON reading_bookmarks(book_id, created_at);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_paragraphs_book ON paragraphs(book_id, "index");',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_pdf_page ON paragraphs(book_id, source_pdf_page, "index") WHERE source_pdf_page IS NOT NULL;',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_chapters_book ON chapters(book_id, "index");',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_paragraphs_chapter ON paragraphs(chapter_id, "index");',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_vocab_lemma ON vocab_entries(lemma);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_vocab_status ON vocab_entries(status);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_review_due ON review_states(due_at);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_books_hash ON books(content_hash);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_vocab_contexts_vocab ON vocab_contexts(vocab_id, is_primary, created_at);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_vocab_contexts_book ON vocab_contexts(book_id);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_vocab_profiles_state ON vocab_profiles(profile_id, language, user_state);',
    );
  }
}

/// Include committed WAL pages. Publish the snapshot only after SQLite has
/// verified it. Aborting here leaves the old file untouched and retryable.
void preservePreUpgradeDatabaseSnapshotIfNeeded(
  File dbFile, {
  int targetVersion = 5,
}) {
  if (!dbFile.existsSync() || dbFile.lengthSync() == 0) return;
  final backup = File('${dbFile.path}.pre_v$targetVersion.bak');
  final source = raw_sqlite.sqlite3.open(
    dbFile.path,
    mode: raw_sqlite.OpenMode.readOnly,
  );
  try {
    final version =
        source.select('PRAGMA user_version;').single.values.first as int;
    if (version <= 0 || version >= targetVersion) return;
    if (backup.existsSync() && _validSnapshot(backup, version)) return;
    final scratch = Directory(
      backup.parent.path,
    ).createTempSync('.pre_upgrade_');
    try {
      final temporary = File(p.join(scratch.path, 'snapshot.sqlite'));
      source.execute('VACUUM INTO ?', [temporary.path]);
      if (!_validSnapshot(temporary, version)) {
        throw StateError('Database snapshot verification failed');
      }
      temporary.renameSync(backup.path);
    } finally {
      scratch.deleteSync(recursive: true);
    }
  } finally {
    source.close();
  }
}

bool _validSnapshot(File file, int version) {
  if (file.lengthSync() == 0) return false;
  try {
    final db = raw_sqlite.sqlite3.open(
      file.path,
      mode: raw_sqlite.OpenMode.readOnly,
    );
    try {
      return db.select('PRAGMA user_version;').single.values.first == version &&
          db.select('PRAGMA quick_check;').single.values.first == 'ok';
    } finally {
      db.close();
    }
  } on raw_sqlite.SqliteException {
    return false;
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dir = await getApplicationSupportDirectory();
    final dbDir = Directory(p.join(dir.path, 'LingferV2'));
    await dbDir.create(recursive: true);
    final file = File(p.join(dbDir.path, 'lingfer_v2.sqlite'));
    preservePreUpgradeDatabaseSnapshotIfNeeded(file, targetVersion: 6);
    return NativeDatabase.createInBackground(file);
  });
}
