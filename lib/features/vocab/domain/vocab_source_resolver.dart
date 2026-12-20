import '../../../core/db/app_database.dart';
import '../../../core/db/books_dao.dart';
import '../../../core/db/reader_dao.dart';
import '../../../core/db/vocab_dao.dart';
import '../../lexicon/domain/gloss_selector.dart';
import 'review_quiz_engine.dart';

enum SourceJumpResolutionKind {
  ready,
  missingBook,
  unreliableLocation,
}

class SourceJumpResolution {
  const SourceJumpResolution({
    required this.kind,
    required this.sourceTitle,
    this.bookId = '',
    this.paragraphId = '',
    this.highlightWord = '',
  });

  final SourceJumpResolutionKind kind;
  final String sourceTitle;
  final String bookId;
  final String paragraphId;
  final String highlightWord;

  bool get canJump =>
      kind == SourceJumpResolutionKind.ready &&
      bookId.isNotEmpty &&
      paragraphId.isNotEmpty;
}

/// Verifies source book availability and paragraph match reliability before
/// navigating back to source text (`L1.4 · 只有位置匹配可靠时才跳转`).
abstract final class VocabSourceResolver {
  static final RegExp _tokenRe = RegExp(r"[A-Za-z]+(?:['’-][A-Za-z]+)*");

  static String _norm(String raw) =>
      normalizeExtractedSentence(raw).toLowerCase();

  static List<String> _contentTokens(String text) {
    return _tokenRe
        .allMatches(text.toLowerCase())
        .map((m) => m.group(0)!)
        .where((w) => w.length >= 3)
        .toList(growable: false);
  }

  /// Scores `[0.0 .. 1.0]` how reliably [paragraphText] matches the saved
  /// [sentence] and target [surface] / [lemma].
  static double scoreParagraphMatch({
    required String paragraphText,
    required String sentence,
    required String surface,
    required String lemma,
  }) {
    if (paragraphText.trim().isEmpty) return 0.0;
    final hasWord = locateTargetWordSpan(
          sentence: paragraphText,
          surface: surface,
          lemma: lemma,
        ) !=
        null;

    final normSent = _norm(sentence);
    if (normSent.isEmpty) {
      return hasWord ? 0.85 : 0.0;
    }

    final normPara = _norm(paragraphText);
    if (normPara.contains(normSent)) {
      return hasWord ? 1.0 : 0.92;
    }

    if (!hasWord) return 0.0;

    final sentTokens = _contentTokens(normSent);
    if (sentTokens.isEmpty) return 0.80;
    final paraTokenSet = _contentTokens(normPara).toSet();
    var hits = 0;
    for (final tok in sentTokens) {
      if (paraTokenSet.contains(tok)) hits++;
    }
    return hits / sentTokens.length;
  }

  static Future<Paragraph?> findReliableParagraphInBook({
    required ReaderDao readerDao,
    required String bookId,
    required String preferredParagraphId,
    required String sentence,
    required String surface,
    required String lemma,
  }) async {
    if (preferredParagraphId.trim().isNotEmpty) {
      final direct = await readerDao.getParagraphById(preferredParagraphId);
      if (direct != null && direct.bookId == bookId) {
        final directScore = scoreParagraphMatch(
          paragraphText: direct.content,
          sentence: sentence,
          surface: surface,
          lemma: lemma,
        );
        if (directScore >= 0.72) {
          return direct;
        }
      }
    }

    // Without a usable sentence, we cannot search other paragraphs reliably.
    if (sentence.trim().isEmpty) return null;

    final total = await readerDao.countParagraphsForBook(bookId);
    if (total <= 0) return null;
    final allParas = await readerDao.getParagraphsForBookPaginated(
      bookId: bookId,
      limit: total.clamp(1, 12000),
      offset: 0,
    );

    Paragraph? best;
    var bestScore = 0.0;
    var secondBestScore = 0.0;

    for (final para in allParas) {
      final score = scoreParagraphMatch(
        paragraphText: para.content,
        sentence: sentence,
        surface: surface,
        lemma: lemma,
      );
      if (score > bestScore) {
        secondBestScore = bestScore;
        bestScore = score;
        best = para;
      } else if (score > secondBestScore) {
        secondBestScore = score;
      }
    }

    if (best == null || bestScore < 0.74) return null;
    // Reject ambiguous ties unless it is a verbatim sentence containment match
    if (bestScore < 0.98 && (bestScore - secondBestScore) < 0.08) {
      return null;
    }
    return best;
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
  }) async {
    final targetWord = surface.trim().isNotEmpty ? surface.trim() : lemma.trim();
    if (bookId.trim().isEmpty) {
      return SourceJumpResolution(
        kind: SourceJumpResolutionKind.missingBook,
        sourceTitle: fallbackTitle,
      );
    }

    final book = await booksDao.getBookById(bookId);
    if (book == null) {
      return SourceJumpResolution(
        kind: SourceJumpResolutionKind.missingBook,
        sourceTitle: fallbackTitle,
      );
    }

    final matched = await findReliableParagraphInBook(
      readerDao: readerDao,
      bookId: book.id,
      preferredParagraphId: paragraphId,
      sentence: sentence,
      surface: surface,
      lemma: lemma,
    );
    if (matched == null) {
      return SourceJumpResolution(
        kind: SourceJumpResolutionKind.unreliableLocation,
        sourceTitle: book.title,
      );
    }

    if (matched.id != paragraphId) {
      await vocabDao.relinkVocabContextSource(
        vocabId: vocabId,
        contextId: contextId,
        bookId: book.id,
        bookTitleSnapshot: book.title,
        paragraphId: matched.id,
      );
    }

    return SourceJumpResolution(
      kind: SourceJumpResolutionKind.ready,
      sourceTitle: book.title,
      bookId: book.id,
      paragraphId: matched.id,
      highlightWord: targetWord,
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
    required String sentence,
    required String surface,
    required String lemma,
  }) async {
    final book = await booksDao.getBookById(candidateBookId);
    if (book == null) {
      return const SourceJumpResolution(
        kind: SourceJumpResolutionKind.missingBook,
        sourceTitle: '',
      );
    }

    final matched = await findReliableParagraphInBook(
      readerDao: readerDao,
      bookId: book.id,
      preferredParagraphId: '',
      sentence: sentence,
      surface: surface,
      lemma: lemma,
    );
    if (matched == null) {
      return SourceJumpResolution(
        kind: SourceJumpResolutionKind.unreliableLocation,
        sourceTitle: book.title,
      );
    }

    await vocabDao.relinkVocabContextSource(
      vocabId: vocabId,
      contextId: contextId,
      bookId: book.id,
      bookTitleSnapshot: book.title,
      paragraphId: matched.id,
    );

    return SourceJumpResolution(
      kind: SourceJumpResolutionKind.ready,
      sourceTitle: book.title,
      bookId: book.id,
      paragraphId: matched.id,
      highlightWord: surface.trim().isNotEmpty ? surface.trim() : lemma.trim(),
    );
  }
}
