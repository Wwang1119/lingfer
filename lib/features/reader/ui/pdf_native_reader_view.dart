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

/// Continuous vertical original-layout PDF reader with pinch/double-tap zoom,
/// tap-any-word contextual DeepSeek lookup, soft ultra-syllabus word tints,
/// revisit dotted underlines, and clearance-safe micro-glosses (`Phase F`).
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
    super.key,
  });

  final String pdfPath;
  final double initialProgressPercent;
  final List<Paragraph> fallbackParagraphs;
  final int userLevel;
  final GlossDensity density;
  final bool glossEnabled;
  final Set<String> knownLemmas;
  final Set<String> vocabLemmas;
  final LexiconDataSource lexicon;
  final void Function(double progress, Paragraph? nearestParagraph)
      onProgressChanged;
  final VoidCallback onCenterTap;
  final void Function(TappedWordContext wordCtx, String? prefetchedSense)
      onWordTap;

  @override
  ConsumerState<PdfNativeReaderView> createState() =>
      _PdfNativeReaderViewState();
}

class _PdfNativeReaderViewState extends ConsumerState<PdfNativeReaderView> {
  final ItemScrollController _itemScrollCtrl = ItemScrollController();
  final ItemPositionsListener _positionsListener =
      ItemPositionsListener.create();
  final TransformationController _zoomCtrl = TransformationController();

  PdfPageGlossController? _ctrl;
  bool _loadingDoc = true;
  bool _isZoomed = false;
  int _currentPage = 0;
  int? _selectedPage;
  int? _selectedWordIdx;
  Offset? _lastDoubleTapLocal;

  @override
  void initState() {
    super.initState();
    _zoomCtrl.addListener(_onZoomChanged);
    _positionsListener.itemPositions.addListener(_onPositionsChanged);
    _initController();
  }

  void _onZoomChanged() {
    final zoomed = _zoomCtrl.value.getMaxScaleOnAxis() > 1.03;
    if (zoomed != _isZoomed && mounted) {
      setState(() => _isZoomed = zoomed);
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
    final startPage = total <= 1
        ? 0
        : (widget.initialProgressPercent.clamp(0.0, 1.0) * (total - 1))
            .round()
            .clamp(0, total - 1);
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
          if (mounted) {
            setState(() {});
            _schedulePrefetch(centerPage);
          }
        },
      );
    }
    _schedulePrefetch(centerPage);
  }

  void _schedulePrefetch(int page) {
    _ctrl?.schedulePrefetchAroundPage(
      currentPage: page,
      userLevel: widget.userLevel,
      density: widget.density,
      glossEnabled: widget.glossEnabled,
      knownLemmas: widget.knownLemmas,
      vocabLemmas: widget.vocabLemmas,
      lexicon: widget.lexicon,
      onUpdated: () {
        if (mounted) setState(() {});
      },
    );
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

  void _handleDoubleTap() {
    if (_isZoomed) {
      _zoomCtrl.value = Matrix4.identity();
      return;
    }
    final focal = _lastDoubleTapLocal ?? const Offset(180, 300);
    const s = 1.85;
    _zoomCtrl.value = Matrix4.identity()
      ..translateByDouble(-focal.dx * (s - 1), -focal.dy * (s - 1), 0, 1)
      ..scaleByDouble(s, s, 1, 1);
  }

  @override
  void dispose() {
    _positionsListener.itemPositions.removeListener(_onPositionsChanged);
    _zoomCtrl.removeListener(_onZoomChanged);
    _zoomCtrl.dispose();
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

    return GestureDetector(
      onDoubleTapDown: (d) => _lastDoubleTapLocal = d.localPosition,
      onDoubleTap: _handleDoubleTap,
      child: InteractiveViewer(
        transformationController: _zoomCtrl,
        minScale: 1.0,
        maxScale: 3.5,
        panEnabled: _isZoomed,
        child: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ScrollablePositionedList.builder(
                itemScrollController: _itemScrollCtrl,
                itemPositionsListener: _positionsListener,
                initialScrollIndex: initialIdx,
                physics: _isZoomed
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
        onTapLocal: (localPos, renderedSize) =>
            _handlePageTap(ctrl, pageIdx, layout, localPos, renderedSize),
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
      ),
      ctrl.prefetchedSenseForPage(pageIdx, lemma),
    );
  }
}
