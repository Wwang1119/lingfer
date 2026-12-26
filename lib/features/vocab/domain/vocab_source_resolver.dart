import '../../../core/db/app_database.dart';
import '../../../core/db/books_dao.dart';
import '../../../core/db/reader_dao.dart';
import '../../../core/db/vocab_dao.dart';
import 'vocab_passage.dart';

enum SourceJumpResolutionKind {
  ready,
  missingBook,
  unreliableLocation,
  changed,
}

class SourceJumpResolution {
  const SourceJumpResolution({
    required this.kind,
    required this.sourceTitle,
    this.bookId = '',
    this.paragraphId = '',
    this.highlightWord = '',
    this.wordOffset,
  });

  final SourceJumpResolutionKind kind;
  final String sourceTitle;
  final String bookId;
  final String paragraphId;
  final String highlightWord;
  final int? wordOffset;

  bool get canJump =>
      kind == SourceJumpResolutionKind.ready &&
      bookId.isNotEmpty &&
      paragraphId.isNotEmpty;
}

/// Verifies source book availability and paragraph match reliability before
/// navigating back to source text (`L1.4 · 只有位置匹配可靠时才跳转`).
abstract final class VocabSourceResolver {
  static double scoreParagraphMatch({
    required String paragraphText,
    required String sentence,
    required String surface,
    required String lemma,
  }) => VocabPassage(
    sentence: sentence,
    surface: surface,
    lemma: lemma,
  ).score(paragraphText);

  static Future<Paragraph?> findReliableParagraphInBook({
    required ReaderDao readerDao,
    required String bookId,
    required String preferredParagraphId,
    bool Function()? cancelled,
    required String sentence,
    required String surface,
    required String lemma,
  }) async {
    final query = VocabPassage(
      sentence: sentence,
      surface: surface,
      lemma: lemma,
    );
    if (preferredParagraphId.trim().isNotEmpty) {
      final direct = await readerDao.getParagraphById(preferredParagraphId);
      if (direct != null &&
          direct.bookId == bookId &&
          query.score(direct.content) > 0) {
        return direct;
      }
    }
    if (!query.canSearch) return null;
    Paragraph? only;
    await for (final row in readerDao.sourceCandidates(bookId, query.anchor)) {
      if (cancelled?.call() == true) return null;
      if (query.score(row.content) <= 0) continue;
      if (only != null) return null;
      only = row;
    }
    return only;
  }

  static Future<SourceJumpResolution> resolveJump({
    required BooksDao booksDao,
    required ReaderDao readerDao,
    required VocabDao vocabDao,
    required String vocabId,
    String? contextId,
    required String bookId,
    required String paragraphId,
    required String sentence,
    required String surface,
    required String lemma,
    required String fallbackTitle,
    bool Function()? cancelled,
  }) async {
    return _resolve(
      booksDao: booksDao,
      readerDao: readerDao,
      vocabDao: vocabDao,
      vocabId: vocabId,
      contextId: contextId,
      bookId: bookId,
      paragraphId: paragraphId,
      sentence: sentence,
      surface: surface,
      lemma: lemma,
      fallbackTitle: fallbackTitle,
      cancelled: cancelled,
    );
  }

  /// Verifies whether a user-selected imported book (`在本机选择原文`) reliably
  /// contains [sentence] + [surface]/[lemma], relinking ONLY on reliable match.
  static Future<SourceJumpResolution> tryRelinkToBook({
    required BooksDao booksDao,
    required ReaderDao readerDao,
    required VocabDao vocabDao,
    required String vocabId,
    String? contextId,
    required String candidateBookId,
    ({String bookId, String paragraphId})? expectedSource,
    bool Function()? cancelled,
    required String sentence,
    required String surface,
    required String lemma,
  }) async {
    return _resolve(
      booksDao: booksDao,
      readerDao: readerDao,
      vocabDao: vocabDao,
      vocabId: vocabId,
      contextId: contextId,
      bookId: candidateBookId,
      sentence: sentence,
      surface: surface,
      lemma: lemma,
      fallbackTitle: '',
      cancelled: cancelled,
      expectedSource: expectedSource,
    );
  }

  static Future<SourceJumpResolution> _resolve({
    required BooksDao booksDao,
    required ReaderDao readerDao,
    required VocabDao vocabDao,
    required String vocabId,
    String? contextId,
    required String bookId,
    String? paragraphId,
    ({String bookId, String paragraphId})? expectedSource,
    required String sentence,
    required String surface,
    required String lemma,
    required String fallbackTitle,
    bool Function()? cancelled,
  }) async {
    final book = bookId.isEmpty ? null : await booksDao.getBookById(bookId);
    if (book == null) {
      return SourceJumpResolution(
        kind: SourceJumpResolutionKind.missingBook,
        sourceTitle: fallbackTitle,
      );
    }
    final changed = SourceJumpResolution(
      kind: SourceJumpResolutionKind.changed,
      sourceTitle: book.title,
    );
    final saved = await vocabDao.getVocabWithSourceById(vocabId);
    if (saved == null || saved.entry.lemma != lemma) return changed;
    final row = contextId == null
        ? saved.primaryContext
        : saved.contexts.where((e) => e.id == contextId).firstOrNull;
    final source = (
      bookId: row?.bookId ?? saved.entry.bookId,
      paragraphId: row?.paragraphId ?? saved.entry.paragraphId,
    );
    if ((expectedSource != null && source != expectedSource) ||
        (contextId != null && row == null) ||
        (row?.sentence ?? saved.entry.sentence) != sentence ||
        (row?.surface ?? saved.entry.surface) != surface ||
        (paragraphId != null &&
            ((row?.bookId ?? saved.entry.bookId) != bookId ||
                (row?.paragraphId ?? saved.entry.paragraphId) !=
                    paragraphId))) {
      return changed;
    }
    final match = await findReliableParagraphInBook(
      readerDao: readerDao,
      bookId: book.id,
      preferredParagraphId: paragraphId ?? '',
      cancelled: cancelled,
      sentence: sentence,
      surface: surface,
      lemma: lemma,
    );
    if (match == null) {
      return SourceJumpResolution(
        kind: SourceJumpResolutionKind.unreliableLocation,
        sourceTitle: book.title,
      );
    }

    final valid = await vocabDao.relinkVocabContextSource(
      vocabId: vocabId,
      contextId: contextId,
      bookId: book.id,
      bookTitleSnapshot: book.title,
      paragraphId: match.id,
      expected: saved,
      verifiedParagraph: match,
      cancelled: cancelled,
    );
    if (!valid) return changed;
    final focus = VocabPassage(
      sentence: sentence,
      surface: surface,
      lemma: lemma,
    ).locate(match.content);
    return SourceJumpResolution(
      kind: SourceJumpResolutionKind.ready,
      sourceTitle: book.title,
      bookId: book.id,
      paragraphId: match.id,
      highlightWord:
          focus?.word ??
          (surface.trim().isNotEmpty ? surface.trim() : lemma.trim()),
      wordOffset: focus?.start,
    );
  }
}
