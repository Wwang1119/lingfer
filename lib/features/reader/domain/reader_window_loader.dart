part of 'reader_session_controller.dart';

extension ReaderWindowLoader on ReaderSessionHelper {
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

    Paragraph? anchor;
    var resolvedChapterIdx = targetChapterIndex ?? 0;
    if (targetChapterIndex == null && desiredParaId != null) {
      final para = await _readerDao.getParagraphById(desiredParaId);
      if (para != null) {
        final matchIdx = chapters.indexWhere((ch) => ch.id == para.chapterId);
        if (matchIdx >= 0) {
          resolvedChapterIdx = matchIdx;
          anchor = para;
        }
      }
    }
    resolvedChapterIdx = resolvedChapterIdx.clamp(0, chapters.length - 1);

    final startCh = (resolvedChapterIdx - 1).clamp(0, chapters.length - 1);
    final endCh = (resolvedChapterIdx + 1).clamp(0, chapters.length - 1);
    final windowChapterIds = <String>[
      for (var i = startCh; i <= endCh; i++) chapters[i].id,
    ];

    // Keep small adjacent chapters intact. A large single-chapter TXT
    // must never require decoding the whole book just to resume reading.
    const limit = 300;
    var paragraphs = await _readerDao.getParagraphsForChapters(
      windowChapterIds,
      limit: limit + 1,
    );
    if (targetChapterIndex != null) {
      anchor = await _readerDao.firstInChapter(chapters[resolvedChapterIdx].id);
    }
    if (paragraphs.length > limit) {
      final start = ((anchor?.index ?? 0) - limit ~/ 2).clamp(
        0,
        totalCount - limit,
      );
      paragraphs = await _readerDao.rangeForBook(bookId, start, limit);
    }
    final anchorId = anchor?.id;
    final initialIdx = anchorId == null
        ? 0
        : paragraphs.indexWhere((p) => p.id == anchorId);
    await _adaptiveCache.loadSignalsForParagraphWindow(
      vocabDao: _vocabDao,
      paragraphs: paragraphs,
      forceUpdateVisible: true,
    );
    await _booksDao.touchLastOpened(bookId, DateTime.now());

    return ReaderWindowData(
      book: book,
      chapters: chapters,
      activeChapterIndex: resolvedChapterIdx,
      windowParagraphs: paragraphs,
      totalBookParagraphs: totalCount,
      initialScrollIndex: initialIdx < 0 ? 0 : initialIdx,
    );
  }

  /// Item indices are global. Moving the SQLite window never renumbers a list
  /// item that is still on screen, including when scrolling backwards.
  Future<ReaderWindowData> windowAround(
    ReaderWindowData current,
    int index,
  ) async {
    const length = 180;
    final start = (index - length ~/ 2).clamp(
      0,
      (current.totalBookParagraphs - length).clamp(
        0,
        current.totalBookParagraphs,
      ),
    );
    final rows = await _readerDao.rangeForBook(current.book.id, start, length);
    if (rows.isEmpty || _disposed) return current;
    final local = (index - start).clamp(0, rows.length - 1);
    final chapter = current.chapters.indexWhere(
      (c) => c.id == rows[local].chapterId,
    );
    await _adaptiveCache.loadSignalsForParagraphWindow(
      vocabDao: _vocabDao,
      paragraphs: rows,
      forceUpdateVisible: false,
    );
    final ids = rows.map((p) => p.id).toSet();
    _prefetchedParaIds.retainAll(ids);
    _activeContextualSenses.removeWhere((id, _) => !ids.contains(id));
    _deferredContextualSenses.removeWhere((id, _) => !ids.contains(id));
    return ReaderWindowData(
      book: current.book,
      chapters: current.chapters,
      activeChapterIndex: chapter < 0 ? 0 : chapter,
      windowParagraphs: rows,
      totalBookParagraphs: current.totalBookParagraphs,
      initialScrollIndex: local,
    );
  }
}
