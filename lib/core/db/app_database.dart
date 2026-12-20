import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'books_dao.dart';
import 'reader_dao.dart';
import 'tables.dart';
import 'vocab_dao.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: <Type>[
    Books,
    Chapters,
    Paragraphs,
    KnownWords,
    VocabEntries,
    VocabContexts,
    ReviewStates,
    AiCache,
    Highlights,
  ],
  daos: <Type>[
    BooksDao,
    ReaderDao,
    VocabDao,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _openConnection());

  factory AppDatabase.inMemory() {
    return AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
  }

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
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
            await _createIndexes();
          });
        },
      );

  Future<void> _createIndexes() async {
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
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dir = await getApplicationSupportDirectory();
    final dbDir = Directory(p.join(dir.path, 'LingferV2'));
    await dbDir.create(recursive: true);
    final file = File(p.join(dbDir.path, 'lingfer_v2.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}
