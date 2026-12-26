import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/ai/ai_client.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/vocab_dao.dart';
import '../../../core/db/providers.dart';
import '../../importer/data/pdf_importer.dart';
import '../../importer/domain/pdf_page_layout.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../domain/pdf_continuous_zoom_controller.dart';
import '../domain/pdf_page_gloss_controller.dart';
import 'pdf_page_overlay_painter.dart';
import 'pdf_selection_overlay_widgets.dart';
import 'reader_sheets.dart' show readerAdaptiveMutationTickProvider;

/// Continuous document-wide zoom & vertical PDF stream (`V2.7.0`).
class PdfNativeReaderView extends ConsumerStatefulWidget {
  const PdfNativeReaderView({
    required this.pdfPath,
    required this.initialProgressPercent,
    required this.fallbackParagraphs,
    required this.userLevel,
    required this.density,
    required this.glossEnabled,
    required this.knownLemmas,
    required this.vocabLemmas,
    required this.lexicon,
    this.onProgressChanged,
    required this.onCenterTap,
    required this.onWordTap,
    required this.onPassageSelected,
    this.toolbarVisible = false,
    this.adaptiveEnabled = false,
    this.vocabDao,
    this.personalBoostLemmas = const <String>{},
    this.onDismissToolbar,
    this.languageCode = 'en',
    this.jumpToPageRequest,
    this.zoomBridge,
    this.initialPageFraction = 0,
    this.onLocationChanged,
    super.key,
  });

  final String pdfPath, languageCode;
  final double initialProgressPercent, initialPageFraction;
  final void Function(
    int page,
    double fraction,
    double progress,
    Paragraph? paragraph,
  )?
  onLocationChanged;
  final List<Paragraph> fallbackParagraphs;
  final int userLevel;
  final int? jumpToPageRequest;
  final PdfViewZoomBridge? zoomBridge;
  final VocabDao? vocabDao;
  final GlossDensity density;
  final bool glossEnabled, toolbarVisible, adaptiveEnabled;
  final Set<String> knownLemmas, vocabLemmas, personalBoostLemmas;
  final LexiconDataSource lexicon;
  final void Function(double progress, Paragraph? nearestParagraph)?
  onProgressChanged;
  final VoidCallback onCenterTap;
  final VoidCallback? onDismissToolbar;
  final void Function(TappedWordContext, String?) onWordTap;
  final void Function(String, int, {required bool openGuideTab})
  onPassageSelected;

  @override
  ConsumerState<PdfNativeReaderView> createState() =>
      _PdfNativeReaderViewState();
}

class _PdfNativeReaderViewState extends ConsumerState<PdfNativeReaderView> {
  final ScrollController _scrollCtrl = ScrollController();
  final PdfContinuousZoomController _zoom = PdfContinuousZoomController();
  int _maxGesturePointers = 1, _currentPage = 0;
  bool _pendingInitialJump = true,
      _draggingSelection = false,
      _loadingDoc = true;
  PdfPageGlossController? _ctrl;
  int? _selectedPage, _selectedWordIdx, _activeSelectionPage;
  VoidCallback? _activeSelectionClearer;

  void _updateActiveSelection(int pageIdx, bool active, VoidCallback clearer) {
    if (active) {
      widget.onDismissToolbar?.call();
      if (_activeSelectionPage != null && _activeSelectionPage != pageIdx) {
        _activeSelectionClearer?.call();
      }
      if (_activeSelectionPage != pageIdx || _activeSelectionClearer == null) {
        setState(() {
          _activeSelectionPage = pageIdx;
          _activeSelectionClearer = clearer;
        });
      }
    } else if (_activeSelectionPage == pageIdx) {
      setState(() {
        _activeSelectionPage = null;
        _activeSelectionClearer = null;
      });
    }
  }

  void _bindZoomBridge() => widget.zoomBridge?.bind(
    currentScale: _zoom.scale,
    onRequestScale: _handleExternalScaleRequest,
  );

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_onScrollOffsetChanged);
    _bindZoomBridge();
    _initController();
  }

  @override
  void didUpdateWidget(covariant PdfNativeReaderView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.zoomBridge != oldWidget.zoomBridge) {
      oldWidget.zoomBridge?.unbind(_handleExternalScaleRequest);
      _bindZoomBridge();
    }
    if (widget.languageCode != oldWidget.languageCode && _ctrl != null) {
      _ctrl!.updateLanguageCode(widget.languageCode);
      _loadWindowAround(_currentPage);
    }
    final req = widget.jumpToPageRequest;
    if (req != null &&
        req != oldWidget.jumpToPageRequest &&
        _ctrl != null &&
        req >= 0 &&
        req < _ctrl!.pageSizes.length) {
      _currentPage = req;
      _loadWindowAround(req);
      _jumpToPageIndex(req);
    }
  }

  Future<void> _initController() async {
    final ctrl = PdfPageGlossController(
      pdfPath: widget.pdfPath,
      pdfImporter: ref.read(pdfImporterProvider),
      fallbackParagraphs: widget.fallbackParagraphs,
      loadParagraphs: widget.fallbackParagraphs.isEmpty
          ? null
          : (page) => ref
                .read(readerDaoProvider)
                .getParagraphsForPdfPage(
                  widget.fallbackParagraphs.first.bookId,
                  page,
                ),
      languageCode: widget.languageCode,
      vocabDao: widget.vocabDao,
      aiClient: ref.read(aiClientProvider),
    );
    _ctrl = ctrl;
    await ctrl.initDocumentSizes();
    if (!mounted) return;
    final total = ctrl.pageSizes.length;
    final maxPage = math.max<int>(0, total - 1);
    final int startPage = widget.jumpToPageRequest != null
        ? widget.jumpToPageRequest!.clamp(0, maxPage)
        : (total <= 1
              ? 0
              : (widget.initialProgressPercent.clamp(0.0, 1.0) * maxPage)
                    .round()
                    .clamp(0, maxPage));
    setState(() {
      _currentPage = startPage;
      _loadingDoc = false;
      _pendingInitialJump = startPage > 0 || widget.initialPageFraction > 0;
    });
    _loadWindowAround(startPage);
  }

  void _jumpToPageIndex(int pageIdx) {
    if (!_scrollCtrl.hasClients ||
        pageIdx < 0 ||
        pageIdx >= _zoom.baseHeights.length) {
      return;
    }
    _scrollCtrl.jumpTo(
      _zoom.pageTopOffset(pageIdx).clamp(0.0, _zoom.computedMaxScroll()),
    );
  }

  static const double _cacheExtent = 220;

  void _updatePageCache(PdfPageGlossController controller, double offset) {
    controller.setDisplayRange(
      _zoom.binarySearchPage(offset - _cacheExtent - 1),
      _zoom.binarySearchPage(offset + _zoom.viewportHeight + _cacheExtent + 1),
    );
  }

  void _reportLocation() {
    final ctrl = _ctrl;
    if (!mounted ||
        ctrl == null ||
        ctrl.pageSizes.isEmpty ||
        !_scrollCtrl.hasClients ||
        _zoom.baseHeights.isEmpty) {
      return;
    }
    final offset = _scrollCtrl.offset;
    _updatePageCache(ctrl, offset);
    final page = _zoom
        .binarySearchPage(offset + 1)
        .clamp(0, ctrl.pageSizes.length - 1);
    final fraction = _zoom.capturePageAnchorFraction(page, offset);
    final end = _zoom.computedMaxScroll();
    final pct = end <= 0 ? 1.0 : (offset / end).clamp(0.0, 1.0);
    widget.onLocationChanged?.call(
      page,
      fraction,
      pct,
      ctrl.paragraphModelForPage(page, fraction),
    );
  }

  void _pageReady() {
    if (!mounted) return;
    setState(() {});
    if (!_pendingInitialJump) _reportLocation();
  }

  void _onScrollOffsetChanged() {
    final ctrl = _ctrl;
    if (ctrl == null || !_scrollCtrl.hasClients || _zoom.baseHeights.isEmpty) {
      return;
    }
    _reportLocation();
    final probeY = _scrollCtrl.offset + _zoom.viewportHeight * 0.28;
    final page = _zoom
        .binarySearchPage(probeY)
        .clamp(0, ctrl.pageSizes.length - 1);
    if (page != _currentPage) {
      setState(() => _currentPage = page);
      _loadWindowAround(page);
      final total = ctrl.pageSizes.length;
      final pct = total <= 1 ? 1.0 : (page / (total - 1)).clamp(0.0, 1.0);
      widget.onProgressChanged?.call(pct, ctrl.paragraphModelForPage(page));
    } else if (_activeSelectionPage != null) {
      setState(() {});
    }
  }

  void _onDocScaleStart(ScaleStartDetails d) {
    if (_scrollCtrl.hasClients) _scrollCtrl.jumpTo(_scrollCtrl.offset);
    _zoom.pinchBaseScale = _zoom.scale;
    _maxGesturePointers = d.pointerCount;
  }

  void _onDocScaleUpdate(ScaleUpdateDetails d) {
    if (d.pointerCount > _maxGesturePointers) {
      _maxGesturePointers = d.pointerCount;
    }
    if (_draggingSelection || _zoom.baseHeights.isEmpty) return;

    if (d.pointerCount >= 2 || (d.scale - 1.0).abs() > 0.004) {
      if (widget.toolbarVisible) widget.onDismissToolbar?.call();
      final nextScroll = _zoom.applyPinchUpdate(
        gestureScale: d.scale,
        focal: d.localFocalPoint,
        focalDelta: d.focalPointDelta,
        currentScrollOffset: _scrollCtrl.hasClients ? _scrollCtrl.offset : 0.0,
      );
      widget.zoomBridge?.reportLiveScale(_zoom.scale);
      setState(() {});
      if (_scrollCtrl.hasClients) _scrollCtrl.jumpTo(nextScroll);
      return;
    }

    if (_scrollCtrl.hasClients && d.focalPointDelta.dy != 0) {
      final nextY = (_scrollCtrl.offset - d.focalPointDelta.dy).clamp(
        0.0,
        _zoom.computedMaxScroll(),
      );
      if ((nextY - _scrollCtrl.offset).abs() > 0.1) _scrollCtrl.jumpTo(nextY);
    }
    if (_zoom.canPanHorizontally && d.focalPointDelta.dx != 0) {
      final nextX = _zoom.clampPanX(_zoom.panX + d.focalPointDelta.dx);
      if ((nextX - _zoom.panX).abs() > 0.1) setState(() => _zoom.panX = nextX);
    }
  }

  void _onDocScaleEnd(ScaleEndDetails d) {
    final canFling = !_draggingSelection && _maxGesturePointers <= 1;
    _maxGesturePointers = 1;
    if (!canFling || !_scrollCtrl.hasClients) return;
    final fling = _zoom.computeFling(
      currentOffset: _scrollCtrl.offset,
      velocityY: d.velocity.pixelsPerSecond.dy,
    );
    if (fling != null) {
      _scrollCtrl.animateTo(
        fling.target,
        duration: fling.duration,
        curve: Curves.decelerate,
      );
    }
  }

  void _handleBackgroundTap() {
    if (_activeSelectionClearer != null) {
      _activeSelectionClearer!.call();
      return;
    }
    if (_selectedPage != null || _selectedWordIdx != null) {
      setState(() {
        _selectedPage = null;
        _selectedWordIdx = null;
      });
    }
    widget.onCenterTap();
  }

  void _handlePageDoubleTap(int pageIdx, Offset localInScaledPage) {
    if (_zoom.baseHeights.isEmpty) return;
    final nextScroll = _zoom.applyDoubleTap(
      pageIdx: pageIdx,
      localInScaledPage: localInScaledPage,
      currentScrollOffset: _scrollCtrl.hasClients ? _scrollCtrl.offset : 0.0,
    );
    widget.zoomBridge?.reportLiveScale(_zoom.scale);
    setState(() {});
    if (_scrollCtrl.hasClients) _scrollCtrl.jumpTo(nextScroll);
  }

  void _handleExternalScaleRequest(double targetScale) {
    if (!mounted) return;
    final nextScroll = _zoom.applyExplicitScale(
      targetScale: targetScale,
      currentScrollOffset: _scrollCtrl.hasClients ? _scrollCtrl.offset : 0.0,
    );
    setState(() {});
    if (_scrollCtrl.hasClients && _zoom.baseHeights.isNotEmpty) {
      _scrollCtrl.jumpTo(nextScroll);
    }
  }

  void _loadWindowAround(int centerPage) {
    final ctrl = _ctrl;
    if (ctrl == null) return;
    for (final p in <int>[centerPage, centerPage + 1, centerPage - 1]) {
      ctrl.ensurePageLoaded(p, onUpdated: _pageReady);
    }
  }

  @override
  void dispose() {
    widget.zoomBridge?.unbind(_handleExternalScaleRequest);
    _scrollCtrl.removeListener(_onScrollOffsetChanged);
    _scrollCtrl.dispose();
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.adaptiveEnabled && widget.vocabDao != null) {
      ref.listen<AsyncValue<int>>(readerAdaptiveMutationTickProvider, (_, _) {
        _ctrl?.refreshWindowSignals(centerPage: _currentPage).then((_) {
          if (mounted) setState(() {});
        });
      });
    }
    final ctrl = _ctrl;
    if (_loadingDoc || ctrl == null) {
      return const Center(child: CupertinoActivityIndicator());
    }
    final totalPages = ctrl.pageSizes.length;
    if (totalPages == 0) return const SizedBox.shrink();
    final palette = LingferAppTheme.paletteOf(context);

    return PopScope(
      canPop: _activeSelectionClearer == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _activeSelectionClearer?.call();
      },
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: _handleBackgroundTap,
        child: SafeArea(
          bottom: false,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final anchorPage =
                  _scrollCtrl.hasClients && _zoom.baseHeights.isNotEmpty
                  ? _zoom
                        .binarySearchPage(_scrollCtrl.offset + 1)
                        .clamp(0, totalPages - 1)
                  : _currentPage.clamp(0, totalPages - 1);
              final anchorFrac = _scrollCtrl.hasClients
                  ? _zoom.capturePageAnchorFraction(
                      anchorPage,
                      _scrollCtrl.offset,
                    )
                  : 0.0;
              final updated = _zoom.ensureBaseGeometry(
                viewW: constraints.maxWidth,
                viewH: constraints.maxHeight,
                dims: ctrl.pageSizes,
              );
              _updatePageCache(
                ctrl,
                _scrollCtrl.hasClients ? _scrollCtrl.offset : 0,
              );
              if (updated) {
                final initJump = _pendingInitialJump;
                _pendingInitialJump = false;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted || !_scrollCtrl.hasClients) return;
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
                      cacheExtent: _cacheExtent,
                      padding: EdgeInsets.only(
                        top: PdfContinuousZoomController.topPad,
                        bottom:
                            PdfContinuousZoomController.bottomPad +
                            MediaQuery.paddingOf(context).bottom,
                      ),
                      itemCount: totalPages,
                      itemExtentBuilder: (i, _) => _zoom.itemExtent(i),
                      itemBuilder: (_, i) =>
                          _buildPageSlot(ctrl, i, totalPages),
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
            },
          ),
        ),
      ),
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
                onPressed: () => setState(() => ctrl.retryPage(pageIdx)),
                child: Text('第 ${pageIdx + 1} 页加载失败，点此重试'),
              ),
            )
          : PdfInteractivePageSurface(
              pageIndex: pageIdx,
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
      setState(() {
        _selectedPage = null;
        _selectedWordIdx = null;
      });
      widget.onCenterTap();
      return;
    }
    setState(() {
      _selectedPage = pageIdx;
      _selectedWordIdx = hitIdx;
    });
    final ctx = ctrl.buildTappedWordContext(
      pageIndex: pageIdx,
      layout: layout,
      wordIndex: hitIdx,
      lexicon: widget.lexicon,
    );
    widget.onWordTap(ctx, ctrl.prefetchedSenseForPage(pageIdx, ctx.lemma));
  }
}
