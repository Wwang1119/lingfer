part of 'reader_screen.dart';

extension _ReaderNavigation on _ReaderScreenState {
  void _flash(String id, [TextRange? range]) {
    _flashTimer?.cancel();
    _focus = ReaderFocus(id, range);
    _flashTimer = Timer(const Duration(milliseconds: 2200), () {
      _update(() => _focus = null);
    });
  }

  void _notice(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _setBookPaging(bool enabled) async {
    final here = _location;
    if (here == null ||
        _isLoading ||
        _window?.canPageHorizontally != true ||
        _window?.horizontal == enabled) {
      return;
    }
    try {
      await ref
          .read(booksDaoProvider)
          .setHorizontalPaging(widget.bookId, enabled);
      if (!mounted) return;
      await _navigate(
        paragraph: here.paragraph.id,
        offset: here.offset,
        remember: false,
      );
    } catch (_) {
      _notice('无法保存阅读方式，请稍后重试。');
    }
  }

  void _onReadingPage(ReaderPage page) {
    final w = _window;
    if (!mounted || _isLoading || w == null || !w.horizontal) return;
    final first = page.slices.first;
    final n = first.paragraph.content.length;
    final fraction = n > 0 ? first.start / n : 0.0;
    _pageIndices = page.slices.map((s) => s.paragraph.index).toList();
    _helper?.updateVisibleParagraphIds(
      page.slices.map((s) => s.paragraph.id).toSet(),
    );
    _recordLocation(
      ReaderLocation(first.paragraph, offset: first.start),
      page.isLast(w.totalBookParagraphs)
          ? 1
          : (first.paragraph.index + fraction) / w.totalBookParagraphs,
    );
    _triggerPrefetchAroundViewport();
    final last = page.slices.last.paragraph.index;
    if ((first.paragraph.index - w.firstIndex < 12 && w.firstIndex > 0) ||
        (w.lastIndex - last < 12 && w.lastIndex + 1 < w.totalBookParagraphs)) {
      unawaited(_moveWindow(w, (first.paragraph.index + last) ~/ 2));
    }
  }

  void _onPositionsChanged() {
    final w = _window;
    if (w == null ||
        w.horizontal ||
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
      final offset = _anchors.offsetFor(paragraph);
      _recordLocation(
        ReaderLocation(paragraph, offset: offset),
        visible.last.index == w.totalBookParagraphs - 1 &&
                visible.last.itemTrailingEdge <= 1
            ? 1
            : (first + (offset / paragraph.content.length.clamp(1, 1 << 30))) /
                  w.totalBookParagraphs,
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
        _anchors.retain(ids);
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
    _anchors = VerticalTextAnchors();
    _pageIndices = const [];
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
    _readingEvidence = false;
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
    PaperSourceLine? proof,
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
      if (proof != null) {
        if (_paper.index?.edition.matches(next.book) != true ||
            !proof.matches(target)) {
          _paper.clear();
          _readingEvidence = false;
          _notice('原文已变更。请从目录重新识别。');
          return;
        }
        _readingEvidence = true;
        _flash(target.id);
      } else if (remember) {
        _readingEvidence = false;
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
