import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/ai/ai_client.dart';
import '../../../core/db/app_database.dart';
import '../../importer/data/pdf_importer.dart';
import '../../importer/domain/pdf_page_layout.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../domain/pdf_page_gloss_controller.dart';
import 'pdf_page_overlay_painter.dart';

/// Continuous vertical original-layout PDF reader (`Stage G2`, Sections 4.1, 4.2, 5.2):
/// - Pointer-count gate (`>= 2` fingers immediately locks outer scroll so pinch-to-zoom succeeds 5/5).
/// - Per-page `InteractiveViewer` (zoom never leaks across pages).
/// - Pure stable marks + 350ms long-press handles / marquee box OCR / cross-page stitch.
class PdfNativeReaderView extends ConsumerStatefulWidget {
  const PdfNativeReaderView({
    required this.pdfPath,
    required this.initialProgressPercent,
    required this.fallbackParagraphs,
    required this.userLevel,
    required this.density,
    required this.glossEnabled,
    required this.longPressOpensDirectDrawer,
    required this.knownLemmas,
    required this.vocabLemmas,
    required this.lexicon,
    required this.onProgressChanged,
    required this.onCenterTap,
    required this.onWordTap,
    required this.onPassageSelected,
    this.jumpToPageRequest,
    super.key,
  });

  final String pdfPath;
  final double initialProgressPercent;
  final List<Paragraph> fallbackParagraphs;
  final int userLevel;
  final GlossDensity density;
  final bool glossEnabled;
  final bool longPressOpensDirectDrawer;
  final Set<String> knownLemmas;
  final Set<String> vocabLemmas;
  final LexiconDataSource lexicon;
  final void Function(double progress, Paragraph? nearestParagraph)
      onProgressChanged;
  final VoidCallback onCenterTap;
  final void Function(TappedWordContext wordCtx, String? prefetchedSense)
      onWordTap;
  final void Function(
    String selectedText,
    int pageIndex, {
    required bool openGuideTab,
  }) onPassageSelected;
  final int? jumpToPageRequest;

  @override
  ConsumerState<PdfNativeReaderView> createState() =>
      _PdfNativeReaderViewState();
}

class _PdfNativeReaderViewState extends ConsumerState<PdfNativeReaderView> {
  final ItemScrollController _itemScrollCtrl = ItemScrollController();
  final ItemPositionsListener _positionsListener =
      ItemPositionsListener.create();

  final Set<int> _downPointers = <int>{};
  final Set<int> _zoomedPages = <int>{};
  bool _draggingSelectionHandle = false;

  PdfPageGlossController? _ctrl;
  bool _loadingDoc = true;
  int _currentPage = 0;
  int? _selectedPage;
  int? _selectedWordIdx;

  bool get _lockOuterScroll =>
      _draggingSelectionHandle ||
      _downPointers.length >= 2 ||
      _zoomedPages.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _positionsListener.itemPositions.addListener(_onPositionsChanged);
    _initController();
  }

  @override
  void didUpdateWidget(covariant PdfNativeReaderView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final req = widget.jumpToPageRequest;
    if (req != null &&
        req != oldWidget.jumpToPageRequest &&
        _ctrl != null &&
        req >= 0 &&
        req < _ctrl!.pageSizes.length) {
      _currentPage = req;
      _loadWindowAround(req);
      if (_itemScrollCtrl.isAttached) {
        _itemScrollCtrl.jumpTo(index: req);
      }
    }
  }

  Future<void> _initController() async {
    final ctrl = PdfPageGlossController(
      pdfPath: widget.pdfPath,
      pdfImporter: ref.read(pdfImporterProvider),
      fallbackParagraphs: widget.fallbackParagraphs,
      aiClient: ref.read(aiClientProvider),
    );
    _ctrl = ctrl;
    await ctrl.initDocumentSizes();
    if (!mounted) return;
    final total = ctrl.pageSizes.length;
    final startPage = widget.jumpToPageRequest != null
        ? widget.jumpToPageRequest!.clamp(0, (total - 1).clamp(0, total))
        : (total <= 1
            ? 0
            : (widget.initialProgressPercent.clamp(0.0, 1.0) * (total - 1))
                .round()
                .clamp(0, total - 1));
    setState(() {
      _currentPage = startPage;
      _loadingDoc = false;
    });
    _loadWindowAround(startPage);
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

  void _onPositionsChanged() {
    final ctrl = _ctrl;
    final positions = _positionsListener.itemPositions.value;
    if (ctrl == null || positions.isEmpty || ctrl.pageSizes.isEmpty) return;

    ItemPosition? top;
    for (final pos in positions) {
      if (pos.itemTrailingEdge > 0.15 &&
          (top == null || pos.index < top.index)) {
        top = pos;
      }
    }
    if (top == null) return;
    final page = top.index.clamp(0, ctrl.pageSizes.length - 1);
    if (page != _currentPage) {
      _currentPage = page;
      _loadWindowAround(page);
      final total = ctrl.pageSizes.length;
      final pct = total <= 1 ? 1.0 : (page / (total - 1)).clamp(0.0, 1.0);
      widget.onProgressChanged(pct, ctrl.paragraphModelForPage(page));
    }
  }

  @override
  void dispose() {
    _positionsListener.itemPositions.removeListener(_onPositionsChanged);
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
    final initialIdx = _currentPage.clamp(0, totalPages - 1);

    return Listener(
      onPointerDown: (e) {
        final before = _lockOuterScroll;
        _downPointers.add(e.pointer);
        if (_lockOuterScroll != before && mounted) setState(() {});
      },
      onPointerUp: (e) {
        final before = _lockOuterScroll;
        _downPointers.remove(e.pointer);
        if (_lockOuterScroll != before && mounted) setState(() {});
      },
      onPointerCancel: (e) {
        final before = _lockOuterScroll;
        _downPointers.remove(e.pointer);
        if (_lockOuterScroll != before && mounted) setState(() {});
      },
      child: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ScrollablePositionedList.builder(
              itemScrollController: _itemScrollCtrl,
              itemPositionsListener: _positionsListener,
              initialScrollIndex: initialIdx,
              physics: _lockOuterScroll
                  ? const NeverScrollableScrollPhysics()
                  : const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                LingferTokens.space12,
                LingferTokens.space16,
                LingferTokens.space12,
                LingferTokens.space32 * 2,
              ),
              itemCount: totalPages,
              itemBuilder: (context, pageIdx) =>
                  _buildPageCard(context, ctrl, pageIdx, totalPages),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPageCard(
    BuildContext context,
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
        longPressOpensDirectDrawer: widget.longPressOpensDirectDrawer,
        onZoomChanged: (zoomed) {
          final before = _lockOuterScroll;
          if (zoomed) {
            _zoomedPages.add(pageIdx);
          } else {
            _zoomedPages.remove(pageIdx);
          }
          if (_lockOuterScroll != before && mounted) setState(() {});
        },
        onSelectionDragChanged: (dragging) {
          if (_draggingSelectionHandle != dragging && mounted) {
            setState(() => _draggingSelectionHandle = dragging);
          }
        },
        onTapLocal: (localPos, renderedSize) =>
            _handlePageTap(ctrl, pageIdx, layout, localPos, renderedSize),
        onPassageSelected: (text, {required openGuideTab}) =>
            widget.onPassageSelected(
          text,
          pageIdx,
          openGuideTab: openGuideTab,
        ),
        onFetchNextPageFirstParagraph: () =>
            ctrl.fetchFirstParagraphTextOfPage(pageIdx + 1),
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
    final hitIdx = layout?.hitTestWordIndex(localPos, renderedSize);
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
    final box = layout.words[hitIdx];
    final lower = box.surface.toLowerCase();
    final lemma = (widget.lexicon.lemmaOf(lower) ?? lower).toLowerCase();
    final entry = widget.lexicon.lookup(lemma) ?? widget.lexicon.lookup(lower);
    final sentence = layout.extractSentenceForWord(hitIdx);
    final paraId = ctrl.paragraphIdForPage(pageIdx);

    widget.onWordTap(
      TappedWordContext(
        surface: box.surface,
        lemma: lemma,
        sentence: sentence,
        paragraphId: paraId,
        entry: entry,
        suspectMerged: box.suspectMerged,
      ),
      ctrl.prefetchedSenseForPage(pageIdx, lemma),
    );
  }
}
