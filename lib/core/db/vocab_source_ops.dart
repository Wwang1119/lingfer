import 'package:drift/drift.dart';

import 'app_database.dart';
import 'vocab_dao.dart';

extension VocabSourceOps on VocabDao {
  /// Check the card, example and actual paragraph in the same transaction
  /// that records the link. A long search must not overwrite a newer edit.
  Future<bool> relinkVocabContextSource({
    required String vocabId,
    String? contextId,
    required String bookId,
    required String bookTitleSnapshot,
    required String paragraphId,
    VocabWithSource? expected,
    Paragraph? verifiedParagraph,
    bool Function()? cancelled,
  }) => transaction(() async {
    final entry = await (select(
      vocabEntries,
    )..where((t) => t.id.equals(vocabId))).getSingleOrNull();
    if (entry == null) return false;
    final rows = await getContextsForVocab(vocabId);
    final explicit = contextId != null && contextId.isNotEmpty;
    final row = explicit
        ? rows.where((r) => r.id == contextId).firstOrNull
        : rows.firstOrNull;
    if (explicit && row == null) return false;

    if (expected != null) {
      final before = explicit
          ? expected.contexts.where((r) => r.id == contextId).firstOrNull
          : expected.primaryContext;
      if (entry.id != expected.entry.id ||
          entry.lemma != expected.entry.lemma ||
          row != before ||
          (row == null && entry != expected.entry)) {
        return false;
      }
    }
    final paragraph =
        await (select(
              paragraphs,
            )..where((p) => p.id.equals(paragraphId) & p.bookId.equals(bookId)))
            .getSingleOrNull();
    if (paragraph == null ||
        (verifiedParagraph != null && paragraph != verifiedParagraph)) {
      return false;
    }
    final bookTitle = await getBookTitleById(bookId);
    if (bookTitle == null || cancelled?.call() == true) return false;
    if ((row?.bookId ?? entry.bookId) == bookId &&
        (row?.paragraphId ?? entry.paragraphId) == paragraphId) {
      return true;
    }

    if (row != null) {
      if (rows.any(
        (other) =>
            other.id != row.id &&
            other.bookId == bookId &&
            other.paragraphId == paragraphId &&
            other.sentence == row.sentence,
      )) {
        return false;
      }
      await (update(
        vocabContexts,
      )..where((t) => t.id.equals(row.id) & t.vocabId.equals(vocabId))).write(
        VocabContextsCompanion(
          bookId: Value(bookId),
          bookTitleSnapshot: Value(
            bookTitle.isEmpty ? bookTitleSnapshot : bookTitle,
          ),
          paragraphId: Value(paragraphId),
        ),
      );
    }
    if (row == null || row.id == rows.first.id) {
      await (update(vocabEntries)..where((t) => t.id.equals(vocabId))).write(
        VocabEntriesCompanion(
          bookId: Value(bookId),
          paragraphId: Value(paragraphId),
        ),
      );
    }
    await attachedDatabase.learningChanges?.examplesChanged(vocabId);
    return true;
  });

  Future<String?> getParagraphTextById(
    String paragraphId, {
    String? bookId,
  }) async {
    if (paragraphId.trim().isEmpty) return null;
    final row = await (select(
      paragraphs,
    )..where((t) => t.id.equals(paragraphId))).getSingleOrNull();
    if (bookId != null && bookId != row?.bookId) return null;
    return row?.content;
  }

  // No need to hydrate every review, book title and example on opening
  // the notebook. Keep each fetch bounded even after a large upgrade.
  Stream<VocabEntry> emptySentenceCandidates() async* {
    const limit = 96;
    String? cursor;
    while (true) {
      final last = cursor;
      final rows =
          await (select(vocabEntries)
                ..where(
                  (t) =>
                      t.sentence.trim().equals('') &
                      t.paragraphId.isNotValue('') &
                      t.bookId.isNotValue(''),
                )
                ..where(
                  (t) => last == null
                      ? const Constant(true)
                      : t.id.isBiggerThanValue(last),
                )
                ..orderBy([(t) => OrderingTerm.asc(t.id)])
                ..limit(limit))
              .get();
      for (final entry in rows) {
        yield entry;
      }
      if (rows.length < limit) return;
      cursor = rows.last.id;
    }
  }
}
