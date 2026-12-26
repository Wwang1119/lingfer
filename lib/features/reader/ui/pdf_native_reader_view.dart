import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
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
import '../../vocab/data/review_schedule.dart';
import '../data/reader_signal_providers.dart';

part 'pdf_reader_gestures.dart';
part 'pdf_reader_viewport.dart';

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
    this.onExit,
    this.onReflow,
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
  final VoidCallback? onDismissToolbar, onExit, onReflow;
  final void Function(TappedWordContext, String?) onWordTap;
  final void Function(String, int, {required bool openGuideTab})
  onPassageSelected;

  @override
  ConsumerState<PdfNativeReaderView> createState() =>
      _PdfNativeReaderViewState();
}

class _PdfNativeReaderViewState extends ConsumerState<PdfNativeReaderView> {
  final ScrollController _scrollCtrl = ScrollController();
  PdfContinuousZoomController _zoom = PdfContinuousZoomController();
  int _maxGesturePointers = 1, _currentPage = 0;
  bool _pendingInitialJump = true,
      _draggingSelection = false,
      _loadingDoc = true;
  PdfPageGlossController? _ctrl;
  int? _selectedPage, _selectedWordIdx, _activeSelectionPage;
  VoidCallback? _activeSelectionClearer;

  void _update(VoidCallback change) {
    if (mounted) setState(change);
  }

  void _updateActiveSelection(int pageIdx, bool active, VoidCallback clearer) {
    if (!mounted) return;
    if (active) {
      widget.onDismissToolbar?.call();
      if (_activeSelectionPage != null && _activeSelectionPage != pageIdx) {
        _activeSelectionClearer?.call();
      }
      if (_activeSelectionPage != pageIdx ||
          _activeSelectionClearer != clearer) {
        setState(() {
          _activeSelectionPage = pageIdx;
          _activeSelectionClearer = clearer;
        });
      }
    } else if (_activeSelectionPage == pageIdx &&
        _activeSelectionClearer == clearer) {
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
    if (widget.pdfPath != oldWidget.pdfPath ||
        widget.vocabDao != oldWidget.vocabDao) {
      _startDocument();
      return;
    }
    if (widget.languageCode != oldWidget.languageCode && _ctrl != null) {
      _ctrl!.updateLanguageCode(widget.languageCode);
      _loadWindowAround(_currentPage);
    }
    if (widget.adaptiveEnabled != oldWidget.adaptiveEnabled ||
        !identical(widget.lexicon, oldWidget.lexicon)) {
      _refreshSignals();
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

  void _startDocument() {
    _ctrl?.dispose();
    _loadingDoc = true;
    _pendingInitialJump = true;
    _selectedPage = _selectedWordIdx = _activeSelectionPage = null;
    _activeSelectionClearer = null;
    _draggingSelection = false;
    _zoom = PdfContinuousZoomController();
    _bindZoomBridge();
    _initController();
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
      signalSource: () =>
          !mounted || !widget.adaptiveEnabled || widget.languageCode != 'en'
          ? null
          : (now: ref.read(reviewClockProvider)(), lexicon: widget.lexicon),
    );
    _ctrl = ctrl;
    try {
      await ctrl.initDocumentSizes();
    } catch (_) {
      // Let the reader retry the native channel or continue in reflow.
    }
    if (!mounted || _ctrl != ctrl) return;
    if (ctrl.pageSizes.isEmpty) {
      setState(() => _loadingDoc = false);
      return;
    }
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
    ctrl.setDisplayRange(startPage, startPage);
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

  Future<void> _refreshSignals() async {
    final ctrl = _ctrl;
    if (ctrl == null) return;
    final changed = await ctrl.refreshWindowSignals(centerPage: _currentPage);
    if (changed && mounted && ctrl == _ctrl) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (widget.adaptiveEnabled && widget.vocabDao != null) {
      ref.listen(readerSignalRevisionProvider, (_, _) => _refreshSignals());
    }
    final ctrl = _ctrl;
    if (_loadingDoc || ctrl == null) {
      return const Center(child: CupertinoActivityIndicator());
    }
    final totalPages = ctrl.pageSizes.length;
    if (totalPages == 0) {
      return _PdfOpenFailure(
        retry: () => setState(_startDocument),
        onReflow: widget.onReflow,
        onExit: widget.onExit ?? () => Navigator.maybePop(context),
      );
    }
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
              return _buildPageWindow(context, constraints, ctrl, palette);
            },
          ),
        ),
      ),
    );
  }
}
