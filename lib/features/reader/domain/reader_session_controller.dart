import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/books_dao.dart';
import '../../../core/db/reader_dao.dart';
import '../../lexicon/domain/gloss_selector.dart';
import '../../lexicon/domain/lexicon_models.dart';

@immutable
class ReaderWindowData {
  const ReaderWindowData({
    required this.book,
    required this.chapters,
    required this.activeChapterIndex,
    required this.windowParagraphs,
    required this.totalBookParagraphs,
    this.initialScrollIndex = 0,
  });

  final Book book;
  final List<Chapter> chapters;
  final int activeChapterIndex;
  final List<Paragraph> windowParagraphs;
  final int totalBookParagraphs;
  final int initialScrollIndex;
}

/// Domain controller handling chapter-window loading, gloss memoization,
/// and 1-second debounced reading progress persistence (`T2.5` & `T2.6`).
class ReaderSessionHelper {
  ReaderSessionHelper({
    required BooksDao booksDao,
    required ReaderDao readerDao,
  })  : _booksDao = booksDao,
        _readerDao = readerDao;

  final BooksDao _booksDao;
  final ReaderDao _readerDao;
  static const Uuid _uuid = Uuid();

  final Map<String, List<WordGloss>> _glossCache = <String, List<WordGloss>>{};
  final Map<String, Set<String>> _chapterSeenByChapterId =
      <String, Set<String>>{};
  String _cacheSignature = '';
  Timer? _progressDebounce;

  Future<ReaderWindowData?> loadBookWindow({
    required String bookId,
    String? targetParagraphId,
    int? targetChapterIndex,
  }) async {
    final book = await _booksDao.getBookById(bookId);
    if (book == null) {
      return null;
    }

    final chapters = await _readerDao.getChaptersForBook(bookId);
    if (chapters.isEmpty) {
      return ReaderWindowData(
        book: book,
        chapters: const <Chapter>[],
        activeChapterIndex: 0,
        windowParagraphs: const <Paragraph>[],
        totalBookParagraphs: 0,
      );
    }

    final totalCount = await _readerDao.countParagraphsForBook(bookId);
    final desiredParaId = targetParagraphId ?? book.progressParagraphId;

    var resolvedChapterIdx = targetChapterIndex ?? 0;
    if (targetChapterIndex == null && desiredParaId != null) {
      final para = await _readerDao.getParagraphById(desiredParaId);
      if (para != null) {
        final matchIdx =
            chapters.indexWhere((ch) => ch.id == para.chapterId);
        if (matchIdx >= 0) {
          resolvedChapterIdx = matchIdx;
        }
      }
    }
    resolvedChapterIdx = resolvedChapterIdx.clamp(0, chapters.length - 1);

    // Only keep current chapter +/- 1 chapter in memory (`T2.5` rule 1)
    final startCh = (resolvedChapterIdx - 1).clamp(0, chapters.length - 1);
    final endCh = (resolvedChapterIdx + 1).clamp(0, chapters.length - 1);
    final windowChapterIds = <String>[
      for (var i = startCh; i <= endCh; i++) chapters[i].id,
    ];

    final paragraphs = <Paragraph>[];
    for (final chId in windowChapterIds) {
      final chParas = await _readerDao.getParagraphsForChapter(chId);
      paragraphs.addAll(chParas);
    }

    var initialIdx = 0;
    if (targetChapterIndex != null) {
      final targetChId = chapters[resolvedChapterIdx].id;
      final found = paragraphs.indexWhere((p) => p.chapterId == targetChId);
      if (found >= 0) {
        initialIdx = found;
      }
    } else if (desiredParaId != null) {
      final found = paragraphs.indexWhere((p) => p.id == desiredParaId);
      if (found >= 0) {
        initialIdx = found;
      }
    }

    await _booksDao.touchLastOpened(bookId, DateTime.now());

    return ReaderWindowData(
      book: book,
      chapters: chapters,
      activeChapterIndex: resolvedChapterIdx,
      windowParagraphs: paragraphs,
      totalBookParagraphs: totalCount,
      initialScrollIndex: initialIdx,
    );
  }

  List<WordGloss> glossesForParagraph({
    required Paragraph paragraph,
    required int userLevel,
    required GlossDensity density,
    required bool glossEnabled,
    required Set<String> knownLemmas,
    required Set<String> vocabLemmas,
    required LexiconDataSource lexicon,
  }) {
    final sig = '$userLevel:${density.name}:$glossEnabled:'
        '${Object.hashAllUnordered(knownLemmas)}:'
        '${Object.hashAllUnordered(vocabLemmas)}';
    if (sig != _cacheSignature) {
      _glossCache.clear();
      _chapterSeenByChapterId.clear();
      _cacheSignature = sig;
    }

    final existing = _glossCache[paragraph.id];
    if (existing != null) {
      return existing;
    }

    final chapterSeen = _chapterSeenByChapterId.putIfAbsent(
      paragraph.chapterId,
      () => <String>{},
    );
    final computed = selectGlosses(
      paragraph: paragraph.content,
      userLevel: userLevel,
      density: density,
      glossEnabled: glossEnabled,
      knownLemmas: knownLemmas,
      vocabLemmas: vocabLemmas,
      lexicon: lexicon,
      chapterSeenLemmas: chapterSeen,
    );
    _glossCache[paragraph.id] = computed;
    return computed;
  }

  void invalidateGlossCache() {
    _glossCache.clear();
    _chapterSeenByChapterId.clear();
  }

  void scheduleProgressSave({
    required String bookId,
    required Paragraph topParagraph,
    required int totalBookParagraphs,
  }) {
    _progressDebounce?.cancel();
    _progressDebounce = Timer(const Duration(seconds: 1), () {
      persistProgressImmediately(
        bookId: bookId,
        topParagraph: topParagraph,
        totalBookParagraphs: totalBookParagraphs,
      );
    });
  }

  Future<void> persistProgressImmediately({
    required String bookId,
    required Paragraph topParagraph,
    required int totalBookParagraphs,
  }) {
    final pct = totalBookParagraphs <= 1
        ? 1.0
        : (topParagraph.index / (totalBookParagraphs - 1)).clamp(0.0, 1.0);
    return _booksDao.updateReadingProgress(
      bookId: bookId,
      paragraphId: topParagraph.id,
      progressPercent: pct,
      openedAt: DateTime.now(),
    );
  }

  Future<bool> toggleHighlight({
    required String bookId,
    required String paragraphId,
  }) {
    return _readerDao.toggleHighlight(
      id: _uuid.v4(),
      bookId: bookId,
      paragraphId: paragraphId,
      now: DateTime.now(),
    );
  }

  void dispose() {
    _progressDebounce?.cancel();
  }
}
