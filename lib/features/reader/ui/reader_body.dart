part of 'reader_screen.dart';

extension _ReaderBody on _ReaderScreenState {
  Future<void> _pagesAppended(AppendedScan result) async {
    final here = _location;
    if (!mounted || here == null || _isLoading) return;
    await _navigate(
      paragraph: here.paragraph.id,
      offset: here.offset,
      remember: false,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(LingferShelfStrings.appended(result.pages)),
          action: SnackBarAction(
            label: LingferShelfStrings.appendView,
            onPressed: () => _navigate(paragraph: result.firstParagraphId),
          ),
        ),
      );
  }

  Widget _buildReaderBody(BuildContext context, ReaderWindowData window) {
    final prefs = ref.watch(readingPrefsProvider);
    final lexicon =
        ref.watch(lexiconDataSourceProvider).asData?.value ??
        InMemoryLexiconDataSource();
    final known =
        ref.watch(readerKnownLemmasProvider).asData?.value ?? const <String>{};
    final vocab =
        ref.watch(readerVocabLemmasProvider).asData?.value ?? const <String>{};
    final boost = prefs.adaptiveGlossEnabled
        ? (ref.watch(readerPersonalBoostLemmasProvider).asData?.value ??
              const <String>{})
        : const <String>{};
    final highlights =
        ref.watch(readerHighlightsProvider(widget.bookId)).asData?.value ??
        const <String>{};
    final isEnglish = prefs.readingLanguage.isEnglish;
    final activeMode = ReadingMode.resolveForBook(
      window.book,
      newBookDefaultOverride: ReadingMode.tryParse(prefs.newBookDefaultMode),
    );
    final showWordMarks = isEnglish && activeMode.showWordMarks;
    final showInlineZh =
        isEnglish &&
        prefs.glossEnabled &&
        activeMode.resolveShowInlineZh(window.book.showInlineZh);
    final resolvedPdfPath = BookStoragePaths.resolvePath(window.book.filePath);
    final isPdfBook =
        window.book.sourceType == 'pdf' &&
        (Platform.isAndroid || Platform.isIOS) &&
        resolvedPdfPath != null &&
        File(resolvedPdfPath).existsSync();
    if (window.isImageOnlyPdf && !isPdfBook) {
      return SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('这本书是扫描件，原版 PDF 已不可用。请从书架重新导入原文件。'),
                CupertinoButton(
                  onPressed: () => leaveReader(context),
                  child: const Text(LingferReaderStrings.returnToShelf),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final showNativePdf = isPdfBook && _pdfOriginalMode;
    final nativePdfInlineZh =
        isEnglish && prefs.glossEnabled && (window.book.showInlineZh ?? true);

    return Stack(
      children: <Widget>[
        if (showNativePdf)
          PdfNativeReaderView(
            key: ValueKey(_navigationEpoch),
            pdfPath: resolvedPdfPath,
            onExit: () => leaveReader(context),
            onReflow: window.isImageOnlyPdf
                ? null
                : () => _switchPdfMode(false),
            initialPageFraction: _pdfFraction,
            languageCode: prefs.readingLanguage.code,
            initialProgressPercent: _liveProgress,
            jumpToPageRequest: _pdfJumpPage,
            zoomBridge: _pdfZoomBridge,
            fallbackParagraphs: window.windowParagraphs,
            userLevel: prefs.userLevel,
            density: prefs.glossDensity,
            glossEnabled: nativePdfInlineZh,
            adaptiveEnabled: prefs.adaptiveGlossEnabled,
            vocabDao: ref.read(vocabDaoProvider),
            knownLemmas: known,
            vocabLemmas: vocab,
            personalBoostLemmas: boost,
            lexicon: lexicon,
            toolbarVisible: _toolbarVisible,
            onDismissToolbar: _dismissToolbarIfVisible,
            onLocationChanged: _onPdfLocation,
            onCenterTap: () =>
                _update(() => _toolbarVisible = !_toolbarVisible),
            onPassageSelected: (txt, page, {required openGuideTab}) =>
                _comprehend(
                  window,
                  activeMode,
                  txt,
                  sourcePdfPage: page,
                  guide: openGuideTab,
                ),
            onWordTap: (wordCtx, prefetched) => openReaderWordLookupSheet(
              context: context,
              ref: ref,
              bookId: widget.bookId,
              wordCtx: wordCtx,
              savedVocabLemmas: vocab,
              activeMode: activeMode,
              paragraphs: window.windowParagraphs,
              helper: _helper,
              overridePrefetchedSense: prefetched,
              onTranslateParagraphFromLookup: (p) =>
                  _comprehend(window, activeMode, p.content, anchorId: p.id),
            ),
          )
        else
          ReflowParagraphViewport(
            key: ValueKey(_navigationEpoch),
            window: window,
            prefs: prefs,
            showWordMarks: showWordMarks,
            showInlineZh: showInlineZh,
            isParallelMode: activeMode == ReadingMode.parallel,
            manuallyTranslatedIds: _manuallyTranslatedIds,
            lexicon: lexicon,
            known: known,
            vocab: vocab,
            personalBoostLemmas: boost,
            highlights: highlights,
            positionsListener: _positionsListener,
            anchors: _anchors,
            location: _location!,
            onPage: _onReadingPage,
            helper: _helper,
            flashingParagraphId: _flashingParagraphId,
            flashingTargetWord: _flashingTargetWord,
            expandedTranslations: _expandedTranslations,
            onScrollActiveChanged: (scrolling) {
              _isActivelyScrolling = scrolling;
              if (scrolling) _helper?.cancelPrefetch();
              if (!scrolling && _pendingAdaptiveRefresh) {
                _pendingAdaptiveRefresh = false;
                _refreshAdaptiveWindowAfterMutation();
              }
            },
            onScrollSettled: _triggerPrefetchAroundViewport,
            onToggleToolbar: () =>
                _update(() => _toolbarVisible = !_toolbarVisible),
            onDismissToolbar: _dismissToolbarIfVisible,
            onWordTap: (wordCtx) {
              if (!isEnglish) return;
              openReaderWordLookupSheet(
                context: context,
                ref: ref,
                bookId: widget.bookId,
                wordCtx: wordCtx,
                savedVocabLemmas: vocab,
                activeMode: activeMode,
                paragraphs: window.windowParagraphs,
                helper: _helper,
                onTranslateParagraphFromLookup: (p) =>
                    _comprehend(window, activeMode, p.content, anchorId: p.id),
              );
            },
            onFigureCitationTap: isPdfBook
                ? (k, n) => _jumpToFigure(window, k, n)
                : null,
            onSelectionPassageAction:
                (txt, {required openGuideTab, anchorId}) => _comprehend(
                  window,
                  activeMode,
                  txt,
                  anchorId: anchorId,
                  guide: openGuideTab,
                ),
            onTranslateParagraph: _translateParagraph,
            onCollapseTranslation: (id) => _update(() {
              _parallelQueue?.collapse(id);
              _manualRequests.remove(id)?.cancel();
              _manuallyTranslatedIds.remove(id);
              _expandedTranslations.remove(id);
            }),
          ),
        if (_readingEvidence && !_toolbarVisible) _paperReturnButton(context),
        buildConfiguredReaderToolbar(
          context: context,
          window: window,
          visible: _toolbarVisible,
          progressPercent: _liveProgress,
          showInlineZh: showNativePdf ? nativePdfInlineZh : showInlineZh,
          activeMode: activeMode,
          isPdfBook: isPdfBook,
          pdfOriginalMode: _pdfOriginalMode,
          pdfZoomBridge: _pdfZoomBridge,
          isEnglishLanguage: isEnglish,
          onPdfModeChanged: _switchPdfMode,
          onReadingModeChanged: _setBookReadingMode,
          location: _location!,
          onPagingChanged: _setBookPaging,
          onJumpChapter: (idx) => _navigate(chapter: idx),
          onBookmark: _jumpBookmark,
          onReturn: _previousLocation == null ? null : _returnToPrevious,
          onGuide: window.book.sourceType == 'pdf' ? _openPaper : null,
          onReaderBack: _readingEvidence ? _openPaper : null,
          onToggleInlineZh: () => _toggleBookInlineZh(
            !(showNativePdf ? nativePdfInlineZh : showInlineZh),
          ),
          trailingToolbarActionBuilder:
              widget.trailingToolbarActionBuilder ??
              (_, book) => book.sourceType == 'scan'
                  ? ScanAppendAction(
                      bookId: book.id,
                      onAppended: _pagesAppended,
                    )
                  : null,
        ),
      ],
    );
  }
}
