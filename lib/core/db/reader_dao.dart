import 'package:drift/drift.dart';

import 'app_database.dart';
import 'tables.dart';

part 'reader_dao.g.dart';

@DriftAccessor(
  tables: <Type>[Chapters, Paragraphs, Highlights, ReadingBookmarks],
)
class ReaderDao extends DatabaseAccessor<AppDatabase> with _$ReaderDaoMixin {
  ReaderDao(super.db);

  Future<List<Chapter>> getChaptersForBook(String bookId) {
    return (select(chapters)
          ..where((t) => t.bookId.equals(bookId))
          ..orderBy(<OrderingTerm Function(Chapters)>[
            (t) => OrderingTerm.asc(t.index),
          ]))
        .get();
  }

  Future<List<Paragraph>> getParagraphsForChapter(String chapterId) {
    return (select(paragraphs)
          ..where((t) => t.chapterId.equals(chapterId))
          ..orderBy(<OrderingTerm Function(Paragraphs)>[
            (t) => OrderingTerm.asc(t.index),
          ]))
        .get();
  }

  Future<List<Paragraph>> getParagraphsForChapters(
    List<String> chapterIds, {
    required int limit,
  }) {
    if (chapterIds.isEmpty) {
      return Future<List<Paragraph>>.value(<Paragraph>[]);
    }
    return (select(paragraphs)
          ..where((t) => t.chapterId.isIn(chapterIds))
          ..limit(limit)
          ..orderBy(<OrderingTerm Function(Paragraphs)>[
            (t) => OrderingTerm.asc(t.index),
          ]))
        .get();
  }

  Future<Paragraph?> firstInChapter(String id) =>
      (select(paragraphs)
            ..where((p) => p.chapterId.equals(id))
            ..orderBy([(p) => OrderingTerm.asc(p.index)])
            ..limit(1))
          .getSingleOrNull();

  Future<List<Paragraph>> rangeForBook(String bookId, int first, int count) =>
      (select(paragraphs)
            ..where(
              (p) =>
                  p.bookId.equals(bookId) & p.index.isBiggerOrEqualValue(first),
            )
            ..orderBy([(p) => OrderingTerm.asc(p.index)])
            ..limit(count))
          .get();

  Future<List<Paragraph>> getParagraphsForBookPaginated({
    required String bookId,
    required int limit,
    required int offset,
  }) {
    return (select(paragraphs)
          ..where((t) => t.bookId.equals(bookId))
          ..orderBy(<OrderingTerm Function(Paragraphs)>[
            (t) => OrderingTerm.asc(t.index),
          ])
          ..limit(limit, offset: offset))
        .get();
  }

  Future<List<Paragraph>> getParagraphsForPdfPage(String bookId, int page) {
    return (select(paragraphs)
          ..where((p) => p.bookId.equals(bookId) & p.sourcePdfPage.equals(page))
          ..orderBy([(p) => OrderingTerm.asc(p.index)]))
        .get();
  }

  Stream<List<ReadingBookmark>> watchBookmarks(String bookId) =>
      (select(readingBookmarks)
            ..where((b) => b.bookId.equals(bookId))
            ..orderBy([(b) => OrderingTerm.desc(b.createdAt)]))
          .watch();

  Future<List<ReadingBookmark>> getBookmarks(String bookId) =>
      (select(readingBookmarks)..where((b) => b.bookId.equals(bookId))).get();

  Future<void> insertBookmark(ReadingBookmarksCompanion bookmark) =>
      into(readingBookmarks).insert(bookmark, mode: InsertMode.insertOrIgnore);

  Future<void> removeBookmark(String bookId, String id) => (delete(
    readingBookmarks,
  )..where((b) => b.bookId.equals(bookId) & b.id.equals(id))).go();

  Future<void> reanchorBookmark(
    ReadingBookmark original,
    ReadingBookmark target,
  ) =>
      (update(readingBookmarks)..where(
            (b) => b.bookId.equals(original.bookId) & b.id.equals(original.id),
          ))
          .write(
            ReadingBookmarksCompanion(
              paragraphId: Value(target.paragraphId),
              textOffset: Value(target.textOffset),
              pdfPage: Value(target.pdfPage),
              pdfFraction: Value(target.pdfFraction),
              excerpt: Value(target.excerpt),
            ),
          );

  Future<Paragraph?> getParagraphById(String paragraphId) {
    return (select(
      paragraphs,
    )..where((t) => t.id.equals(paragraphId))).getSingleOrNull();
  }

  Future<int> countParagraphsForBook(String bookId) async {
    final countExp = paragraphs.id.count();
    final query = selectOnly(paragraphs)
      ..addColumns(<Expression<Object>>[countExp])
      ..where(paragraphs.bookId.equals(bookId));
    final row = await query.getSingle();
    return row.read(countExp) ?? 0;
  }

  /// Literal, parameterized search. A percent or underscore in quoted
  /// text must never broaden the search. Return at most two for uniqueness.
  Future<List<Paragraph>> matchingPassage(
    String bookId,
    String phrase, {
    int? beforeIndex,
    int limit = 2,
  }) async {
    if (phrase.trim().isEmpty) return const [];
    final query = customSelect(
      'SELECT * FROM paragraphs WHERE book_id = ? '
      '${beforeIndex == null ? "" : 'AND "index" < ? '}'
      'AND instr(lower("text"), lower(?)) > 0 ORDER BY "index" LIMIT ?',
      variables: [
        Variable(bookId),
        if (beforeIndex != null) Variable(beforeIndex),
        Variable(phrase),
        Variable(limit),
      ],
      readsFrom: {paragraphs},
    );
    return query.map((row) => paragraphs.map(row.data)).get();
  }

  /// Keyset scan in small batches. A duplicate near the end of a long book
  /// must disqualify an otherwise unique hit near its beginning.
  Stream<Paragraph> sourceCandidates(String bookId, String anchor) async* {
    const limit = 96;
    Paragraph? cursor;
    while (true) {
      final rows = await customSelect(
        'SELECT * FROM paragraphs WHERE book_id = ? '
        '${cursor == null ? "" : 'AND "index" >= ? AND ("index" > ? OR id > ?) '}'
        '${anchor.isEmpty ? "" : 'AND (instr(lower("text"), ?) > 0 OR instr("text", char(10)) > 0 OR instr("text",char(173)) > 0) '}'
        'ORDER BY "index", id LIMIT ?',
        variables: [
          Variable(bookId),
          if (cursor != null) ...[
            Variable(cursor.index),
            Variable(cursor.index),
            Variable(cursor.id),
          ],
          if (anchor.isNotEmpty) Variable(anchor),
          const Variable(limit),
        ],
        readsFrom: {paragraphs},
      ).map((row) => paragraphs.map(row.data)).get();
      for (final row in rows) {
        yield row;
      }
      if (rows.length < limit) break;
      cursor = rows.last;
    }
  }

  /// Legacy vocabulary has the sentence but no reliable book ID. Only an
  /// unambiguous occurrence across the library is safe to attach.
  Future<Paragraph?> uniqueLegacySentence(String sentence) async {
    final text = sentence.trim();
    if (text.length < 6) return null;
    final rows = await customSelect(
      'SELECT * FROM paragraphs WHERE instr(lower("text"),lower(?))>0 LIMIT 2',
      variables: [Variable(text)],
      readsFrom: {paragraphs},
    ).map((row) => paragraphs.map(row.data)).get();
    return rows.length == 1 ? rows.single : null;
  }

  Future<Paragraph?> findCaption(
    String bookId, {
    required bool table,
    required int number,
  }) async {
    final pattern = RegExp(
      table
          ? r'^\s*Table\s+' + number.toString() + r'\b'
          : r'^\s*(?:Figure|Fig\.?)\s+' + number.toString() + r'\b',
      caseSensitive: false,
      multiLine: true,
    );
    final query = customSelect(
      'SELECT * FROM paragraphs WHERE book_id = ? AND lower("text") LIKE ? '
      'ORDER BY "index" LIMIT 64',
      variables: [
        Variable(bookId),
        Variable('%${table ? 'table' : 'fig'}%$number%'),
      ],
      readsFrom: {paragraphs},
    );
    final matches = (await query.map((row) => paragraphs.map(row.data)).get())
        .where((p) => pattern.hasMatch(p.content))
        .take(2)
        .toList();
    return matches.length == 1 ? matches.single : null;
  }

  Stream<Set<String>> watchHighlightedParagraphIds(String bookId) {
    return (select(highlights)..where((t) => t.bookId.equals(bookId)))
        .watch()
        .map((rows) => rows.map((r) => r.paragraphId).toSet());
  }

  Future<Set<String>> getHighlightedParagraphIds(String bookId) async {
    final rows = await (select(
      highlights,
    )..where((t) => t.bookId.equals(bookId))).get();
    return rows.map((r) => r.paragraphId).toSet();
  }

  Future<void> ensureHighlight({
    required String id,
    required String bookId,
    required String paragraphId,
    required DateTime now,
  }) => _writeHighlight(id, bookId, paragraphId, now, toggle: false);

  Future<bool> toggleHighlight({
    required String id,
    required String bookId,
    required String paragraphId,
    required DateTime now,
  }) => _writeHighlight(id, bookId, paragraphId, now, toggle: true);

  Future<bool> _writeHighlight(
    String id,
    String bookId,
    String paragraphId,
    DateTime now, {
    required bool toggle,
  }) {
    return transaction(() async {
      final existing =
          await (select(highlights)..where(
                (t) =>
                    t.bookId.equals(bookId) & t.paragraphId.equals(paragraphId),
              ))
              .get();
      if (existing.isNotEmpty) {
        if (!toggle) return true;
        await (delete(highlights)..where(
              (t) =>
                  t.bookId.equals(bookId) & t.paragraphId.equals(paragraphId),
            ))
            .go();
        return false;
      }
      await into(highlights).insert(
        HighlightsCompanion.insert(
          id: id,
          bookId: bookId,
          paragraphId: paragraphId,
          createdAt: now,
        ),
      );
      return true;
    });
  }
}
