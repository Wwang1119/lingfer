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
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) async {
          await m.createAll();
          await _createIndexes();
        },
        onUpgrade: (Migrator m, int from, int to) async {
          if (from < 2) {
            await m.addColumn(vocabEntries, vocabEntries.status);
            await m.addColumn(vocabEntries, vocabEntries.masteredAt);
            await m.addColumn(books, books.contentHash);
            await _createIndexes();
            // Reconcile previously known words so saved vocab items become mastered.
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
