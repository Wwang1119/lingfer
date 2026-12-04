import 'package:drift/drift.dart';

import 'app_database.dart';
import 'tables.dart';

part 'reader_dao.g.dart';

@DriftAccessor(tables: <Type>[Chapters, Paragraphs, Highlights])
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

  Future<List<Paragraph>> getParagraphsForChapters(List<String> chapterIds) {
    if (chapterIds.isEmpty) {
      return Future<List<Paragraph>>.value(<Paragraph>[]);
    }
    return (select(paragraphs)
          ..where((t) => t.chapterId.isIn(chapterIds))
          ..orderBy(<OrderingTerm Function(Paragraphs)>[
            (t) => OrderingTerm.asc(t.chapterId),
            (t) => OrderingTerm.asc(t.index),
          ]))
        .get();
  }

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

  Future<Paragraph?> getParagraphById(String paragraphId) {
    return (select(paragraphs)..where((t) => t.id.equals(paragraphId)))
        .getSingleOrNull();
  }

  Future<int> countParagraphsForBook(String bookId) async {
    final countExp = paragraphs.id.count();
    final query = selectOnly(paragraphs)
      ..addColumns(<Expression<Object>>[countExp])
      ..where(paragraphs.bookId.equals(bookId));
    final row = await query.getSingle();
    return row.read(countExp) ?? 0;
  }

  Stream<Set<String>> watchHighlightedParagraphIds(String bookId) {
    return (select(highlights)..where((t) => t.bookId.equals(bookId)))
        .watch()
        .map((rows) => rows.map((r) => r.paragraphId).toSet());
  }

  Future<Set<String>> getHighlightedParagraphIds(String bookId) async {
    final rows =
        await (select(highlights)..where((t) => t.bookId.equals(bookId))).get();
    return rows.map((r) => r.paragraphId).toSet();
  }

  Future<bool> toggleHighlight({
    required String id,
    required String bookId,
    required String paragraphId,
    required DateTime now,
  }) async {
    final existing = await (select(highlights)
          ..where(
            (t) => t.bookId.equals(bookId) & t.paragraphId.equals(paragraphId),
          ))
        .getSingleOrNull();
    if (existing != null) {
      await (delete(highlights)..where((t) => t.id.equals(existing.id))).go();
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
  }
}
