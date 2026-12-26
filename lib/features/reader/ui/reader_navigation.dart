part of 'reader_screen.dart';

extension _ReaderNavigation on _ReaderScreenState {
  void _notice(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  void _onPositionsChanged() {
    final w = _window;
    if (w == null ||
        _isLoading ||
        !mounted ||
        (_pdfOriginalMode && isNativePdfBookAvailable(w))) {
      return;
    }
    final visible =
        _positionsListener.itemPositions.value
            .where(
              (p) =>
                  p.itemTrailingEdge > 0 &&
                  p.itemLeadingEdge < 1 &&
                  p.index >= 0 &&
                  p.index < w.totalBookParagraphs,
            )
            .toList()
          ..sort((a, b) => a.index.compareTo(b.index));
    if (visible.isEmpty) return;
    final first = visible.first.index;
    final last = visible.last.index;
    final paragraph = w.at(first);
    _helper?.updateVisibleParagraphIds({
      for (final item in visible)
        if (w.at(item.index) case final p?) p.id,
    });
    if (paragraph != null) {
      _recordLocation(
        ReaderLocation(paragraph),
        w.totalBookParagraphs <= 1 ? 1 : first / (w.totalBookParagraphs - 1),
      );
    }
    final left = first - w.firstIndex;
    final right = w.lastIndex - last;
    if ((left < 12 && w.firstIndex > 0) ||
        (right < 12 && w.lastIndex + 1 < w.totalBookParagraphs)) {
      unawaited(_moveWindow(w, (first + last) ~/ 2));
    }
  }

  Future<void> _moveWindow(ReaderWindowData w, int center) async {
    if (_loadingWindow) return;
    _loadingWindow = true;
    final epoch = _navigationEpoch;
    try {
      final data = await _helper!.windowAround(w, center);
      if (!mounted || epoch != _navigationEpoch || _isLoading) return;
      _update(() {
        _window = data.copyWithBook(_window!.book);
        final ids = data.windowParagraphs.map((p) => p.id).toSet();
        _expandedTranslations.removeWhere((id, _) => !ids.contains(id));
        _manuallyTranslatedIds.retainAll(ids);
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || epoch != _navigationEpoch) return;
        _onPositionsChanged();
        if (!_isActivelyScrolling) _triggerPrefetchAroundViewport();
      });
    } catch (_) {
      _notice('暂时无法载入下一段，请重新打开这本书。');
    } finally {
      _loadingWindow = false;
    }
  }

  void _recordLocation(ReaderLocation next, double progress) {
    final w = _window;
    if (w == null || !mounted || _isLoading) return;
    _location = next;
    _helper?.scheduleProgressSave(
      bookId: widget.bookId,
      topParagraph: next.paragraph,
      totalBookParagraphs: w.totalBookParagraphs,
      textOffset: next.offset,
      pdfPage: next.pdfPage,
      pdfFraction: next.pdfFraction,
      progressPercent: progress,
    );
    final previous = _liveProgress;
    _liveProgress = progress;
    if (_toolbarVisible &&
        (previous * 100).round() != (progress * 100).round()) {
      _update(() {});
    }
  }

  void _onPdfLocation(
    int page,
    double fraction,
    double progress,
    Paragraph? anchor,
  ) {
    if (!mounted || _location == null || !_pdfOriginalMode || _isLoading) {
      return;
    }
    _recordLocation(
      ReaderLocation(
        anchor ?? _location!.paragraph,
        pdfPage: page,
        pdfFraction: fraction,
      ),
      progress,
    );
  }

  void _resetPositionListener() {
    _positionsListener.itemPositions.removeListener(_onPositionsChanged);
    _positionsListener = ItemPositionsListener.create();
    _positionsListener.itemPositions.addListener(_onPositionsChanged);
  }

  void _openPdfPage(int? page, double fraction) {
    _cancelManualRequests();
    _parallelQueue?.clearPending();
    _helper?.cancelPrefetch();
    _update(() {
      _navigationEpoch++;
      _pdfOriginalMode = true;
      _pdfJumpPage = page;
      _pdfFraction = fraction;
      _toolbarVisible = false;
    });
  }

  Future<void> _switchPdfMode(bool original) async {
    final here = _location;
    if (here == null || original == _pdfOriginalMode) return;
    if (original) {
      _openPdfPage(here.paragraph.sourcePdfPage, 0);
      return;
    }
    var target = here.paragraph;
    if (here.pdfPage != null && target.sourcePdfPage != here.pdfPage) {
      final page = await ref
          .read(readerDaoProvider)
          .getParagraphsForPdfPage(widget.bookId, here.pdfPage!);
      if (!mounted) return;
      if (page.isNotEmpty) {
        target = page.first;
      } else {
        _notice('当前页没有可核对的文字，已回到上次的重排位置。');
      }
    }
    await _navigate(paragraph: target.id, remember: false);
  }

  Future<void> _jumpBookmark(ReadingBookmark mark) async {
    if (mark.bookId != widget.bookId || mark.paragraphId == null) return;
    if (mark.pdfPage != null && isNativePdfBookAvailable(_window)) {
      _previousLocation = _location;
      _openPdfPage(mark.pdfPage, mark.pdfFraction ?? 0);
      return;
    }
    await _navigate(paragraph: mark.paragraphId, offset: mark.textOffset);
  }

  void _returnToPrevious() {
    final previous = _previousLocation;
    if (previous == null) return;
    _previousLocation = null;
    if (previous.pdfPage != null) {
      _openPdfPage(previous.pdfPage, previous.pdfFraction ?? 0);
    } else {
      _navigate(
        paragraph: previous.paragraph.id,
        offset: previous.offset,
        remember: false,
      );
    }
  }

  Future<void> _navigate({
    String? paragraph,
    int? chapter,
    int offset = 0,
    bool remember = true,
  }) async {
    final helper = _helper;
    if (helper == null || !mounted || _isLoading) return;
    final epoch = ++_navigationEpoch;
    final previous = _location;
    _resetPositionListener();
    _cancelManualRequests();
    _parallelQueue?.clearPending();
    _helper?.cancelPrefetch();
    _update(() {
      _isLoading = true;
      _toolbarVisible = false;
    });
    try {
      await helper.flushProgress();
      final next = await helper.loadBookWindow(
        bookId: widget.bookId,
        targetParagraphId: paragraph,
        targetChapterIndex: chapter,
      );
      if (!mounted || epoch != _navigationEpoch) return;
      if (next == null || next.windowParagraphs.isEmpty) {
        _notice('未找到这段原文，已保留当前位置。');
        return;
      }
      final target = next.windowParagraphs[next.initialScrollIndex];
      if ((paragraph != null && target.id != paragraph) ||
          (chapter != null && target.chapterId != next.chapters[chapter].id)) {
        _notice('无法确认原文位置，已保留当前位置。');
        return;
      }
      if (remember) _previousLocation = previous;
      _window = next;
      _pdfOriginalMode =
          (next.isImageOnlyPdf ||
              (chapter != null &&
                  _pdfOriginalMode &&
                  target.sourcePdfPage != null)) &&
          isNativePdfBookAvailable(next);
      _pdfJumpPage = _pdfOriginalMode ? target.sourcePdfPage : null;
      _pdfFraction = 0;
      _location = ReaderLocation(target, offset: offset, pdfPage: _pdfJumpPage);
      _liveProgress = next.totalBookParagraphs <= 1
          ? 1
          : target.index / (next.totalBookParagraphs - 1);
    } catch (_) {
      _notice('无法打开这段原文，请稍后重试。');
    } finally {
      if (mounted && epoch == _navigationEpoch) {
        _update(() => _isLoading = false);
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _triggerPrefetchAroundViewport(),
        );
      }
    }
  }
}
