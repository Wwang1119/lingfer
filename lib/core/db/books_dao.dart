import 'package:drift/drift.dart';

import '../books/catalog_editions.dart';
import 'app_database.dart';
import 'tables.dart';

part 'books_dao.g.dart';
part 'sample_positions.dart';

@DriftAccessor(
  tables: <Type>[Books, Chapters, Paragraphs, Highlights, ReadingBookmarks],
)
class BooksDao extends DatabaseAccessor<AppDatabase> with _$BooksDaoMixin {
  BooksDao(super.db);

  Stream<List<Book>> watchAllBooks() {
    return (select(books)..orderBy(<OrderingTerm Function(Books)>[
          (t) => OrderingTerm.desc(t.lastOpenedAt),
          (t) => OrderingTerm.desc(t.addedAt),
        ]))
        .watch();
  }

  Future<List<Book>> getAllBooks() {
    return (select(books)..orderBy(<OrderingTerm Function(Books)>[
          (t) => OrderingTerm.desc(t.lastOpenedAt),
          (t) => OrderingTerm.desc(t.addedAt),
        ]))
        .get();
  }

  Future<Book?> getBookById(String id) {
    return (select(books)..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<Book?> getBookByContentHash(String contentHash) {
    if (contentHash.trim().isEmpty) {
      return Future<Book?>.value(null);
    }
    return (select(books)
          ..where((t) => t.contentHash.equals(contentHash.trim()))
          ..limit(1))
        .getSingleOrNull();
  }

  Future<void> updateBookMetadata({
    required String bookId,
    required String title,
    required String author,
    Book? expected,
  }) async {
    if (title.trim().isEmpty) throw ArgumentError('Book title is required');
    if (expected != null && expected.id != bookId) {
      throw ArgumentError('Mismatched shelf entry');
    }
    // Progress updates may race with editing. Only a changed book or
    // another metadata edit invalidates the original title and author.
    final updateBook = update(books)
      ..where((t) {
        final sameId = t.id.equals(bookId);
        if (expected == null) return sameId;
        final hash = expected.contentHash;
        return sameId &
            t.title.equals(expected.title) &
            t.author.equals(expected.author) &
            (hash == null
                ? t.contentHash.isNull()
                : t.contentHash.equals(hash));
      });
    final written = await updateBook.write(
      BooksCompanion(
        title: Value<String>(title.trim()),
        author: Value<String>(author.trim()),
      ),
    );
    if (written != 1) throw StateError('Shelf entry unavailable or changed');
  }

  Future<void> updateBookCoverPath({
    required String bookId,
    required String? coverPath,
  }) {
    return (update(books)..where((t) => t.id.equals(bookId))).write(
      BooksCompanion(coverPath: Value<String?>(coverPath)),
    );
  }

  Future<void> updateBookStoragePaths({
    required String bookId,
    required String filePath,
    String? coverPath,
    bool updateCover = false,
  }) {
    return (update(books)..where((t) => t.id.equals(bookId))).write(
      BooksCompanion(
        filePath: Value<String>(filePath),
        coverPath: updateCover
            ? Value<String?>(coverPath)
            : const Value<String?>.absent(),
      ),
    );
  }

  Future<void> updateBookReadingMode({
    required String bookId,
    required String readingMode,
    bool? showInlineZh,
  }) {
    return (update(books)..where((t) => t.id.equals(bookId))).write(
      BooksCompanion(
        readingMode: Value<String?>(readingMode),
        showInlineZh: showInlineZh != null
            ? Value<bool?>(showInlineZh)
            : const Value<bool?>.absent(),
      ),
    );
  }

  Future<void> updateBookShowInlineZh({
    required String bookId,
    required bool showInlineZh,
  }) {
    return (update(books)..where((t) => t.id.equals(bookId))).write(
      BooksCompanion(showInlineZh: Value<bool?>(showInlineZh)),
    );
  }

  Future<void> upsertBook(BooksCompanion entry) {
    return into(books).insertOnConflictUpdate(entry);
  }

  Future<void> insertBookWithContent({
    required BooksCompanion book,
    required List<ChaptersCompanion> chapterEntries,
    required List<ParagraphsCompanion> paragraphEntries,
  }) {
    return transaction(() async {
      await into(books).insertOnConflictUpdate(book);
      if (chapterEntries.isNotEmpty) {
        await batch((b) {
          b.insertAllOnConflictUpdate(chapters, chapterEntries);
        });
      }
      if (paragraphEntries.isNotEmpty) {
        await batch((b) {
          b.insertAllOnConflictUpdate(paragraphs, paragraphEntries);
        });
      }
    });
  }

  Future<void> setHorizontalPaging(String bookId, bool enabled) =>
      (update(books)..where((b) => b.id.equals(bookId))).write(
        BooksCompanion(horizontalPaging: Value(enabled)),
      );

  Future<void> updateReadingProgress({
    required String bookId,
    required String paragraphId,
    required double progressPercent,
    required DateTime openedAt,
    int textOffset = 0,
    int? pdfPage,
    double? pdfFraction,
  }) {
    Future<int> save() =>
        (update(books)..where((t) => t.id.equals(bookId))).write(
          BooksCompanion(
            progressParagraphId: Value<String?>(paragraphId),
            progressOffset: Value(textOffset),
            progressPdfPage: Value(pdfPage),
            progressPdfFraction: Value(pdfFraction?.clamp(0.0, 1.0)),
            progressPercent: Value<double>(progressPercent.clamp(0.0, 1.0)),
            lastOpenedAt: Value<DateTime?>(openedAt),
          ),
        );
    final sink = attachedDatabase.learningChanges;
    if (sink == null) return save();
    return transaction(() async {
      if (await save() > 0) await sink.positionChanged(bookId);
    });
  }

  Future<void> touchLastOpened(String bookId, DateTime openedAt) {
    return (update(books)..where((t) => t.id.equals(bookId))).write(
      BooksCompanion(lastOpenedAt: Value<DateTime?>(openedAt)),
    );
  }

  /// Deletes the book and its chapters, paragraphs, and highlights while
  /// intentionally preserving `vocab_entries` so saved words survive deletion.
  Future<void> deleteBookCascade(String bookId) {
    return transaction(() async {
      await (delete(
        readingBookmarks,
      )..where((t) => t.bookId.equals(bookId))).go();
      await (delete(highlights)..where((t) => t.bookId.equals(bookId))).go();
      await (delete(paragraphs)..where((t) => t.bookId.equals(bookId))).go();
      await (delete(chapters)..where((t) => t.bookId.equals(bookId))).go();
      await (delete(books)..where((t) => t.id.equals(bookId))).go();
    });
  }
}
