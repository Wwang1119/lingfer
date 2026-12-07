import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/physics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/ai/ai_client.dart';
import '../../../core/db/app_database.dart';
import '../../importer/data/pdf_importer.dart';
import '../../importer/domain/pdf_page_layout.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../domain/pdf_page_gloss_controller.dart';
import 'pdf_page_overlay_painter.dart';

/// Continuous vertical original-layout PDF reader (`V2.6 P0-1` / `R1`, `R2`, `R4`):
/// - Outer `ListView.builder` uses `NeverScrollableScrollPhysics()` permanently so it NEVER competes in the gesture arena.
/// - Per-page `InteractiveViewer` owns 2-finger pinch zoom cleanly and forwards 1-finger pan/fling + zoomed-edge overflow to `_scrollCtrl`.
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
    required this.onProgressChanged,
    required this.onCenterTap,
    required this.onWordTap,
    required this.onPassageSelected,
    this.languageCode = 'en',
    this.jumpToPageRequest,
    super.key,
  });

  final String pdfPath, languageCode;
  final double initialProgressPercent;
  final List<Paragraph> fallbackParagraphs;
  final int userLevel;
  final int? jumpToPageRequest;
  final GlossDensity density;
  final bool glossEnabled;
  final Set<String> knownLemmas, vocabLemmas;
  final LexiconDataSource lexicon;
  final void Function(double progress, Paragraph? nearestParagraph)
      onProgressChanged;
  final VoidCallback onCenterTap;
  final void Function(TappedWordContext wordCtx, String? prefetchedSense)
      onWordTap;
  final void Function(String text, int page, {required bool openGuideTab})
      onPassageSelected;

  @override
  ConsumerState<PdfNativeReaderView> createState() =>
      _PdfNativeReaderViewState();
}

class _PdfNativeReaderViewState extends ConsumerState<PdfNativeReaderView> {
  static const double _kPageFooterHeight = 16.0;

  final ScrollController _scrollCtrl = ScrollController();
  List<double> _pageOffsets = const <double>[];
  double _lastCardWidth = 0;
  bool _pendingInitialJump = true;
  bool _draggingSelection = false;

  PdfPageGlossController? _ctrl;
  bool _loadingDoc = true;
  int _currentPage = 0;
  int? _selectedPage;
  int? _selectedWordIdx;
  int? _activeSelectionPage;
  VoidCallback? _activeSelectionClearer;

  void _updateActiveSelection(int pageIdx, bool active, VoidCallback clearer) {
    if (active) {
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

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_onScrollOffsetChanged);
    _initController();
  }

  @override
  void didUpdateWidget(covariant PdfNativeReaderView oldWidget) {
    super.didUpdateWidget(oldWidget);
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
      languageCode: widget.languageCode,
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
      _pendingInitialJump = startPage > 0;
    });
    _loadWindowAround(startPage);
  }

  void _ensurePageOffsets(double cardWidth, List<PdfPageDimension> dims) {
    if (cardWidth <= 0 || dims.isEmpty) return;
    if ((cardWidth - _lastCardWidth).abs() < 0.5 &&
        _pageOffsets.length == dims.length) {
      return;
    }
    _lastCardWidth = cardWidth;
    final offsets = List<double>.filled(dims.length, 0);
    var acc = 0.0;
    for (var i = 0; i < dims.length; i++) {
      offsets[i] = acc;
      final pageH = cardWidth / dims[i].aspectRatio;
      acc += pageH +
          LingferTokens.space4 +
          _kPageFooterHeight +
          LingferTokens.space16;
    }
    _pageOffsets = offsets;
    if (_pendingInitialJump) {
      _pendingInitialJump = false;
      final target = _currentPage;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _jumpToPageIndex(target);
      });
    }
  }

  void _jumpToPageIndex(int pageIdx) {
    if (!_scrollCtrl.hasClients ||
        pageIdx < 0 ||
        pageIdx >= _pageOffsets.length) {
      return;
    }
    _scrollCtrl.jumpTo(
      _pageOffsets[pageIdx].clamp(0.0, _scrollCtrl.position.maxScrollExtent),
    );
  }

  int _binarySearchPage(double offset) {
    if (_pageOffsets.isEmpty) return 0;
    var lo = 0;
    var hi = _pageOffsets.length - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) >> 1;
      if (_pageOffsets[mid] <= offset + 80.0) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return lo;
  }

  void _onScrollOffsetChanged() {
    final ctrl = _ctrl;
    if (ctrl == null || !_scrollCtrl.hasClients || _pageOffsets.isEmpty) return;
    final page = _binarySearchPage(_scrollCtrl.offset)
        .clamp(0, ctrl.pageSizes.length - 1);
    if (page != _currentPage) {
      _currentPage = page;
      _loadWindowAround(page);
      final total = ctrl.pageSizes.length;
      final pct = total <= 1 ? 1.0 : (page / (total - 1)).clamp(0.0, 1.0);
      widget.onProgressChanged(pct, ctrl.paragraphModelForPage(page));
    }
  }

  void _handleSingleFingerPan(double dy) {
    if (_draggingSelection || !_scrollCtrl.hasClients || dy == 0) return;
    final next = (_scrollCtrl.offset - dy)
        .clamp(0.0, _scrollCtrl.position.maxScrollExtent);
    if ((next - _scrollCtrl.offset).abs() > 0.1) _scrollCtrl.jumpTo(next);
  }

  void _handleSingleFingerFling(double velocityDy) {
    if (_draggingSelection ||
        !_scrollCtrl.hasClients ||
        velocityDy.abs() < 180.0) {
      return;
    }
    final sim = FrictionSimulation(0.06, _scrollCtrl.offset, -velocityDy);
    final target = sim.finalX.clamp(0.0, _scrollCtrl.position.maxScrollExtent);
    final dist = (target - _scrollCtrl.offset).abs();
    if (dist < 4.0) return;
    _scrollCtrl.animateTo(
      target,
      duration: Duration(milliseconds: (dist * 0.55).round().clamp(140, 400)),
      curve: Curves.decelerate,
    );
  }

  void _loadWindowAround(int centerPage) {
    final ctrl = _ctrl;
    if (ctrl == null) return;
    for (final p in <int>[centerPage, centerPage + 1, centerPage - 1]) {
      ctrl.ensurePageLoaded(
        p,
        onUpdated: () {
          if (mounted) setState(() {});
        },
      );
    }
  }

  @override
  void dispose() {
    _scrollCtrl.removeListener(_onScrollOffsetChanged);
    _scrollCtrl.dispose();
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _ctrl;
    if (_loadingDoc || ctrl == null) {
      return const Center(child: CupertinoActivityIndicator());
    }
    final totalPages = ctrl.pageSizes.length;
    if (totalPages == 0) {
      return const SizedBox.shrink();
    }

    return PopScope(
      canPop: _activeSelectionClearer == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _activeSelectionClearer?.call();
      },
      child: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final cardWidth = math.max(
                  100.0,
                  constraints.maxWidth - LingferTokens.space12 * 2,
                );
                _ensurePageOffsets(cardWidth, ctrl.pageSizes);
                return ListView.builder(
                  controller: _scrollCtrl,
                  physics: const NeverScrollableScrollPhysics(),
                  cacheExtent: 1200,
                  padding: const EdgeInsets.fromLTRB(
                    LingferTokens.space12,
                    LingferTokens.space16,
                    LingferTokens.space12,
                    LingferTokens.space32 * 2,
                  ),
                  itemCount: totalPages,
                  itemBuilder: (context, pageIdx) =>
                      _buildPageCard(ctrl, pageIdx, totalPages),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPageCard(
    PdfPageGlossController ctrl,
    int pageIdx,
    int totalPages,
  ) {
    ctrl.ensurePageLoaded(
      pageIdx,
      onUpdated: () {
        if (mounted) setState(() {});
      },
    );
    final dim = ctrl.pageSizes[pageIdx];
    final png = ctrl.cachedPagePng(pageIdx);
    final layout = ctrl.cachedPageLayout(pageIdx);
    final overlays = ctrl.buildOverlaysForPage(
      pageIndex: pageIdx,
      userLevel: widget.userLevel,
      density: widget.density,
      glossEnabled: widget.glossEnabled,
      knownLemmas: widget.knownLemmas,
      vocabLemmas: widget.vocabLemmas,
      lexicon: widget.lexicon,
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: LingferTokens.space16),
      child: PdfInteractivePageSurface(
        pageIndex: pageIdx,
        totalPages: totalPages,
        dimension: dim,
        pngBytes: png,
        layout: layout,
        overlays: overlays,
        selectedWordIndex: _selectedPage == pageIdx ? _selectedWordIdx : null,
        footerHeight: _kPageFooterHeight,
        onSingleFingerPan: _handleSingleFingerPan,
        onSingleFingerFling: _handleSingleFingerFling,
        onSelectionDragChanged: (dragging) => _draggingSelection = dragging,
        onActiveSelectionChanged: (active, clearer) =>
            _updateActiveSelection(pageIdx, active, clearer),
        onTapLocal: (localPos, renderedSize) =>
            _handlePageTap(ctrl, pageIdx, layout, localPos, renderedSize),
        onPassageSelected: (text, {required openGuideTab}) =>
            widget.onPassageSelected(
          text,
          pageIdx,
          openGuideTab: openGuideTab,
        ),
        onFetchPrevPageTail: () => ctrl.paragraphTailOfPage(pageIdx - 1),
        onFetchNextPageHead: () => ctrl.paragraphHeadOfPage(pageIdx + 1),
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
