part of 'books_dao.dart';

/// Called only inside the first insert transaction for a verified full edition.
/// A missing, edited or repeated paragraph stays on the original book.
extension SamplePositions on BooksDao {
  Future<void> copySamplePositions(String newId, String catalogId) async {
    for (final edition in previousEditions.entries) {
      if (!edition.value.partial || edition.value.id != catalogId) continue;
      final original = await getBookByContentHash(edition.key);
      if (original == null || original.id == newId) continue;
      final old = await (select(
        paragraphs,
      )..where((p) => p.bookId.equals(original.id))).get();
      final current = await (select(
        paragraphs,
      )..where((p) => p.bookId.equals(newId))).get();
      final sources = _uniquePassages(old);
      final targets = _uniquePassages(current);
      final matches = <String, Paragraph>{};
      for (final entry in sources.entries) {
        final from = entry.value;
        final to = targets[entry.key];
        if (from != null && to != null) matches[from.id] = to;
      }
      final position = matches[original.progressParagraphId];
      if (position != null && original.lastOpenedAt != null) {
        await updateReadingProgress(
          bookId: newId,
          paragraphId: position.id,
          textOffset: (original.progressOffset ?? 0).clamp(
            0,
            position.content.length,
          ),
          progressPercent: current.length <= 1
              ? 0
              : position.index / (current.length - 1),
          openedAt: original.lastOpenedAt!,
        );
      }
      final marks = await (select(
        highlights,
      )..where((h) => h.bookId.equals(original.id))).get();
      final bookmarks = await (select(
        readingBookmarks,
      )..where((b) => b.bookId.equals(original.id))).get();
      await batch((batch) {
        for (final mark in marks) {
          final target = matches[mark.paragraphId];
          if (target == null) continue;
          batch.insert(
            highlights,
            mark.copyWith(
              id: '$newId:${mark.id}',
              bookId: newId,
              paragraphId: target.id,
            ),
          );
        }
        for (final bookmark in bookmarks) {
          final target = matches[bookmark.paragraphId];
          if (target == null) continue;
          batch.insert(
            readingBookmarks,
            bookmark.copyWith(
              id: '$newId:${bookmark.id}',
              bookId: newId,
              paragraphId: Value(target.id),
              textOffset: bookmark.textOffset.clamp(0, target.content.length),
            ),
          );
        }
      });
    }
  }
}

Map<String, Paragraph?> _uniquePassages(List<Paragraph> rows) {
  final unique = <String, Paragraph?>{};
  for (final row in rows) {
    if (row.content.trim().isEmpty) continue;
    unique.update(row.content, (_) => null, ifAbsent: () => row);
  }
  return unique;
}
