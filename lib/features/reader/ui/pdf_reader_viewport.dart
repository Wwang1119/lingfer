part of 'pdf_native_reader_view.dart';

extension _PdfViewport on _PdfNativeReaderViewState {
  void _restoreAnchor(BoxConstraints constraints, PdfPageGlossController ctrl) {
    final totalPages = ctrl.pageSizes.length;
    final anchorPage = _scrollCtrl.hasClients && _zoom.baseHeights.isNotEmpty
        ? _zoom
              .binarySearchPage(_scrollCtrl.offset + 1)
              .clamp(0, totalPages - 1)
        : _currentPage.clamp(0, totalPages - 1);
    final anchorFrac = _scrollCtrl.hasClients
        ? _zoom.capturePageAnchorFraction(anchorPage, _scrollCtrl.offset)
        : 0.0;
    final updated = _zoom.ensureBaseGeometry(
      viewW: constraints.maxWidth,
      viewH: constraints.maxHeight,
      dims: ctrl.pageSizes,
    );
    if (!_pendingInitialJump) {
      _updatePageCache(ctrl, _scrollCtrl.hasClients ? _scrollCtrl.offset : 0);
    }
    if (updated) {
      final initJump = _pendingInitialJump;
      _pendingInitialJump = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _ctrl != ctrl || !_scrollCtrl.hasClients) return;
        if (initJump) {
          _scrollCtrl.jumpTo(
            _zoom.reanchoredOffsetForPage(
              anchorPage,
              widget.initialPageFraction,
            ),
          );
        } else if (_scrollCtrl.hasClients) {
          _scrollCtrl.jumpTo(
            _zoom.reanchoredOffsetForPage(anchorPage, anchorFrac),
          );
        }
        _reportLocation();
      });
    }
  }

  Widget _buildPageWindow(
    BuildContext context,
    BoxConstraints constraints,
    PdfPageGlossController ctrl,
    LingferPalette palette,
  ) {
    _restoreAnchor(constraints, ctrl);
    final totalPages = ctrl.pageSizes.length;
    return Stack(
      children: <Widget>[
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _handleBackgroundTap,
          onScaleStart: _onDocScaleStart,
          onScaleUpdate: _onDocScaleUpdate,
          onScaleEnd: _onDocScaleEnd,
          child: ListView.builder(
            controller: _scrollCtrl,
            physics: const NeverScrollableScrollPhysics(),
            cacheExtent: _PdfNativeReaderViewState._cacheExtent,
            padding: EdgeInsets.only(
              top: PdfContinuousZoomController.topPad,
              bottom:
                  PdfContinuousZoomController.bottomPad +
                  MediaQuery.paddingOf(context).bottom,
            ),
            itemCount: totalPages,
            itemExtentBuilder: (i, _) => _zoom.itemExtent(i),
            itemBuilder: (_, i) => _buildPageSlot(ctrl, i, totalPages),
          ),
        ),
        PdfCornerPageIndicator(
          currentPage: _currentPage,
          totalPages: totalPages,
          palette: palette,
          toolbarVisible: widget.toolbarVisible,
        ),
      ],
    );
  }

  Widget _buildPageSlot(
    PdfPageGlossController ctrl,
    int pageIdx,
    int totalPages,
  ) {
    ctrl.ensurePageLoaded(pageIdx, onUpdated: _pageReady);
    final scaledW = _zoom.basePageWidth * _zoom.scale,
        scaledH = _zoom.baseHeights[pageIdx] * _zoom.scale;
    final effPanX = _zoom.effectivePanX;
    final layout = ctrl.cachedPageLayout(pageIdx);
    final bottomGap = pageIdx + 1 < totalPages
        ? PdfContinuousZoomController.pageGap
        : 0.0;
    final scrollY = _scrollCtrl.hasClients ? _scrollCtrl.offset : 0.0;
    return PdfZoomedPageSlot(
      viewportWidth: _zoom.viewportWidth,
      scaledWidth: scaledW,
      scaledHeight: scaledH,
      effectivePanX: effPanX,
      bottomGap: bottomGap,
      child: ctrl.failedToRender(pageIdx)
          ? Center(
              child: CupertinoButton(
                onPressed: () => _update(() => ctrl.retryPage(pageIdx)),
                child: Text(LingferReaderStrings.retryPdfPage(pageIdx + 1)),
              ),
            )
          : PdfInteractivePageSurface(
              pageIndex: pageIdx,
              languageCode: widget.languageCode,
              totalPages: totalPages,
              pageSize: Size(scaledW, scaledH),
              visibleLeftInPage: math.max(0.0, -effPanX),
              visibleTopInPage: _zoom.visibleTopInPage(pageIdx, scrollY),
              visibleWidth: _zoom.viewportWidth,
              pngBytes: ctrl.cachedPagePng(pageIdx),
              layout: layout,
              overlays: ctrl.buildOverlaysForPage(
                pageIndex: pageIdx,
                userLevel: widget.userLevel,
                density: widget.density,
                glossEnabled: widget.glossEnabled,
                adaptiveEnabled: widget.adaptiveEnabled,
                knownLemmas: widget.knownLemmas,
                vocabLemmas: widget.vocabLemmas,
                lexicon: widget.lexicon,
                personalBoostLemmas: widget.personalBoostLemmas,
              ),
              selectedWordIndex: _selectedPage == pageIdx
                  ? _selectedWordIdx
                  : null,
              onSelectionDragChanged: (d) => _draggingSelection = d,
              onActiveSelectionChanged: (a, c) =>
                  _updateActiveSelection(pageIdx, a, c),
              onDoubleTapLocal: (pos) => _handlePageDoubleTap(pageIdx, pos),
              onTapLocal: (pos, sz) =>
                  _handlePageTap(ctrl, pageIdx, layout, pos, sz),
              onPassageSelected: (txt, {required openGuideTab}) => widget
                  .onPassageSelected(txt, pageIdx, openGuideTab: openGuideTab),
            ),
    );
  }

  void _handlePageTap(
    PdfPageGlossController ctrl,
    int pageIdx,
    PdfPageLayoutData? layout,
    Offset localPos,
    Size renderedSize,
  ) {
    final hitIdx = widget.languageCode == 'en'
        ? layout?.hitTestWordIndex(localPos, renderedSize)
        : null;
    if (layout == null || hitIdx == null) {
      _update(() {
        _selectedPage = null;
        _selectedWordIdx = null;
      });
      widget.onCenterTap();
      return;
    }
    _update(() {
      _selectedPage = pageIdx;
      _selectedWordIdx = hitIdx;
    });
    final ctx = ctrl.buildTappedWordContext(
      pageIndex: pageIdx,
      layout: layout,
      wordIndex: hitIdx,
      lexicon: widget.lexicon,
    );
    widget.onWordTap(ctx, null);
  }
}

class _PdfOpenFailure extends StatelessWidget {
  const _PdfOpenFailure({
    required this.retry,
    required this.onExit,
    this.onReflow,
  });
  final VoidCallback retry, onExit;
  final VoidCallback? onReflow;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(LingferTokens.space24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                LingferReaderStrings.cannotOpenPdf,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: palette.ink,
                  fontSize: LingferTokens.fontSizeBody,
                ),
              ),
              const SizedBox(height: LingferTokens.space16),
              CupertinoButton.filled(
                onPressed: retry,
                child: const Text(LingferStrings.retry),
              ),
              if (onReflow != null)
                CupertinoButton(
                  onPressed: onReflow,
                  child: const Text(LingferStrings.pdfSwitchToReflow),
                ),
              CupertinoButton(
                onPressed: onExit,
                child: const Text(LingferReaderStrings.returnToShelf),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
