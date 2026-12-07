import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../importer/domain/pdf_page_layout.dart';
import '../../importer/domain/pdf_paragraph_extractor.dart';
import '../domain/pdf_crop_ocr_helper.dart';
import '../domain/pdf_page_gloss_controller.dart';
import '../domain/pdf_selection_state.dart';
import 'pdf_pure_marks_painter.dart';
import 'selection_floating_capsule.dart';

/// Per-page interactive PDF surface (`V2.6 P0-1`, `P0-2`, `P0-3`).
class PdfInteractivePageSurface extends StatefulWidget {
  const PdfInteractivePageSurface({
    required this.pageIndex,
    required this.totalPages,
    required this.dimension,
    required this.pngBytes,
    required this.layout,
    required this.overlays,
    required this.selectedWordIndex,
    required this.footerHeight,
    required this.onSingleFingerPan,
    required this.onSingleFingerFling,
    required this.onSelectionDragChanged,
    required this.onTapLocal,
    required this.onPassageSelected,
    required this.onFetchPrevPageTail,
    required this.onFetchNextPageHead,
    super.key,
  });

  final int pageIndex;
  final int totalPages;
  final PdfPageDimension dimension;
  final Uint8List? pngBytes;
  final PdfPageLayoutData? layout;
  final List<PdfWordOverlayItem> overlays;
  final int? selectedWordIndex;
  final double footerHeight;
  final ValueChanged<double> onSingleFingerPan;
  final ValueChanged<double> onSingleFingerFling;
  final ValueChanged<bool> onSelectionDragChanged;
  final void Function(Offset localPos, Size renderedSize) onTapLocal;
  final void Function(String selectedText, {required bool openGuideTab})
      onPassageSelected;
  final Future<PdfParagraphSelection?> Function() onFetchPrevPageTail;
  final Future<PdfParagraphSelection?> Function() onFetchNextPageHead;

  @override
  State<PdfInteractivePageSurface> createState() =>
      _PdfInteractivePageSurfaceState();
}

class _PdfInteractivePageSurfaceState extends State<PdfInteractivePageSurface> {
  final TransformationController _zoomCtrl = TransformationController();
  final PdfPageSelectionState _sel = PdfPageSelectionState();
  bool _isZoomed = false;
  Offset? _doubleTapLocal;
  double _lastZoomTranslateY = 0;
  int _maxGesturePointers = 1;

  final Set<int> _downPointers = <int>{};
  Timer? _longPressTimer;
  Offset? _pressDownPos;

  @override
  void initState() {
    super.initState();
    _zoomCtrl.addListener(_handleZoomMatrix);
  }

  void _handleZoomMatrix() {
    final z = _zoomCtrl.value.getMaxScaleOnAxis() > 1.03;
    if (z != _isZoomed) setState(() => _isZoomed = z);
  }

  @override
  void dispose() {
    _longPressTimer?.cancel();
    _zoomCtrl.removeListener(_handleZoomMatrix);
    _zoomCtrl.dispose();
    super.dispose();
  }

  void _syncScrollLock() =>
      widget.onSelectionDragChanged(_sel.locksOuterScroll);

  void _clearSelection() {
    setState(_sel.clear);
    _syncScrollLock();
  }

  void _enterMarqueeArmed() {
    setState(_sel.enterMarqueeArmed);
    _syncScrollLock();
  }

  void _handleDoubleTap(Size pageSize) {
    if (_sel.mode != PdfSelectMode.idle) return;
    if (_isZoomed) {
      _zoomCtrl.value = Matrix4.identity();
      return;
    }
    final f =
        _doubleTapLocal ?? Offset(pageSize.width * 0.5, pageSize.height * 0.4);
    _zoomCtrl.value = Matrix4.identity()
      ..translateByDouble(-f.dx, -f.dy, 0, 1)
      ..scaleByDouble(2.0, 2.0, 1, 1);
  }

  void _onPointerDown(PointerDownEvent e, Size pageSize) {
    _downPointers.add(e.pointer);
    final local = e.localPosition;
    if (_downPointers.length == 1 &&
        _sel.handlePointerDown(local, pageSize, widget.layout)) {
      _syncScrollLock();
      return;
    }
    if (_downPointers.length >= 2) {
      _longPressTimer?.cancel();
      return;
    }
    _pressDownPos = local;
    _longPressTimer?.cancel();
    _longPressTimer = Timer(const Duration(milliseconds: 350), () {
      if (!mounted || _downPointers.length != 1) return;
      _activateLongPressSelection(local, pageSize);
    });
  }

  void _onPointerMove(PointerMoveEvent e, Size pageSize) {
    if (_pressDownPos != null &&
        (e.localPosition - _pressDownPos!).distance > 10.0) {
      _longPressTimer?.cancel();
      _pressDownPos = null;
    }
    if (_sel.handlePointerMove(e.localPosition, pageSize, widget.layout)) {
      setState(() {});
    }
  }

  Future<void> _onPointerUpOrCancel(int pointer) async {
    _downPointers.remove(pointer);
    _longPressTimer?.cancel();
    _pressDownPos = null;
    final needsEval = _sel.handlePointerUp();
    _syncScrollLock();
    if (needsEval) {
      setState(() {});
      await _evaluateMarquee(forceOcr: false);
    }
  }

  void _activateLongPressSelection(Offset localPos, Size pageSize) {
    final layout = widget.layout;
    final hitIdx = (layout == null || layout.words.isEmpty)
        ? null
        : layout.hitTestWordIndex(localPos, pageSize);
    if (layout == null || hitIdx == null) {
      HapticFeedback.lightImpact();
      return;
    }
    HapticFeedback.selectionClick();
    final paraSel = layout.extractParagraphForWord(hitIdx);
    setState(() => _sel.selectParagraph(paraSel));
    _syncScrollLock();
    unawaited(_tryAutoStitchAdjacentPages(paraSel));
  }

  Future<void> _tryAutoStitchAdjacentPages(PdfParagraphSelection paraSel) async {
    if ((paraSel.reachedColumnBottom || paraSel.touchesPageEnd) &&
        widget.pageIndex + 1 < widget.totalPages) {
      final nextHead = await widget.onFetchNextPageHead();
      if (mounted &&
          _sel.mode == PdfSelectMode.wordRange &&
          nextHead != null &&
          PdfParagraphExtractor.shouldAutoAppendNextHead(
            currentParagraphText: paraSel.text,
            nextHeadText: nextHead.text,
          )) {
        setState(() {
          _sel.stitchedTail = nextHead.text;
          _sel.autoStitchedNextPage = widget.pageIndex + 2;
        });
      }
    }
    if (paraSel.reachedColumnTop && widget.pageIndex > 0) {
      final prevTail = await widget.onFetchPrevPageTail();
      if (mounted &&
          _sel.mode == PdfSelectMode.wordRange &&
          prevTail != null &&
          PdfParagraphExtractor.shouldAutoAppendNextHead(
            currentParagraphText: prevTail.text,
            nextHeadText: paraSel.text,
          )) {
        setState(() {
          _sel.stitchedHead = prevTail.text;
          _sel.autoStitchedPrevPage = widget.pageIndex;
        });
      }
    }
  }

  Future<void> _evaluateMarquee({required bool forceOcr}) async {
    await _sel.evaluateMarquee(
      layout: widget.layout,
      pagePngBytes: widget.pngBytes,
      forceOcr: forceOcr,
    );
    if (mounted) setState(() {});
  }

  void _onScaleStart(ScaleStartDetails d) {
    _lastZoomTranslateY = _zoomCtrl.value.getTranslation().y;
    _maxGesturePointers = d.pointerCount;
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    if (d.pointerCount > _maxGesturePointers) {
      _maxGesturePointers = d.pointerCount;
    }
    if (_sel.locksOuterScroll ||
        d.pointerCount >= 2 ||
        (d.scale - 1.0).abs() > 0.01) {
      _lastZoomTranslateY = _zoomCtrl.value.getTranslation().y;
      return;
    }
    if (!_isZoomed) {
      widget.onSingleFingerPan(d.focalPointDelta.dy);
      return;
    }
    final nextTy = _zoomCtrl.value.getTranslation().y;
    final consumedDy = nextTy - _lastZoomTranslateY;
    _lastZoomTranslateY = nextTy;
    final residualDy = d.focalPointDelta.dy - consumedDy;
    if (residualDy.abs() > 0.5) widget.onSingleFingerPan(residualDy);
  }

  void _onScaleEnd(ScaleEndDetails d) {
    if (!_sel.locksOuterScroll && _maxGesturePointers <= 1 && !_isZoomed) {
      widget.onSingleFingerFling(d.velocity.pixelsPerSecond.dy);
    }
    _maxGesturePointers = 1;
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final canStitchNext = _sel.canStitchNext(
      layout: widget.layout,
      pageIndex: widget.pageIndex,
      totalPages: widget.totalPages,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        AspectRatio(
          aspectRatio: widget.dimension.aspectRatio,
          child: LayoutBuilder(
            builder: (_, c) => _buildZoomableSurface(
              Size(c.maxWidth, c.maxHeight),
              palette,
              canStitchNext,
            ),
          ),
        ),
        const SizedBox(height: LingferTokens.space4),
        SizedBox(
          height: widget.footerHeight,
          child: Text(
            '${widget.pageIndex + 1} / ${widget.totalPages}',
            style: TextStyle(
              color: palette.inkSecondary,
              fontSize: LingferTokens.fontSizeGloss,
              height: 1.2,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildZoomableSurface(
    Size pageSize,
    LingferPalette palette,
    bool canStitchNext,
  ) {
    return InteractiveViewer(
      transformationController: _zoomCtrl,
      minScale: 1.0,
      maxScale: 3.5,
      panEnabled: _isZoomed && !_sel.locksOuterScroll,
      scaleEnabled: !_sel.locksOuterScroll,
      onInteractionStart: _onScaleStart,
      onInteractionUpdate: _onScaleUpdate,
      onInteractionEnd: _onScaleEnd,
      child: Listener(
        onPointerDown: (e) => _onPointerDown(e, pageSize),
        onPointerMove: (e) => _onPointerMove(e, pageSize),
        onPointerUp: (e) => _onPointerUpOrCancel(e.pointer),
        onPointerCancel: (e) => _onPointerUpOrCancel(e.pointer),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onDoubleTapDown: (d) => _doubleTapLocal = d.localPosition,
          onDoubleTap: () => _handleDoubleTap(pageSize),
          onTapUp: (d) {
            if (_sel.mode != PdfSelectMode.idle) {
              _clearSelection();
              return;
            }
            widget.onTapLocal(d.localPosition, pageSize);
          },
          child: Stack(
            children: <Widget>[
              Positioned.fill(
                child: PdfPagePaperCanvas(
                  pngBytes: widget.pngBytes,
                  layout: widget.layout,
                  overlays: widget.overlays,
                  selectedWordIndex: widget.selectedWordIndex,
                  rangeStart: _sel.rangeStart,
                  rangeEnd: _sel.rangeEnd,
                  marqueeNorm: _sel.marqueeNorm,
                  palette: palette,
                ),
              ),
              if (_sel.showSelectionCapsule)
                Positioned(
                  left: 8,
                  right: 8,
                  top: PdfCropOcrHelper.computeCapsuleTopOffset(
                    pageSize: pageSize,
                    layout: widget.layout,
                    rangeStart: _sel.rangeStart,
                    marqueeNorm: _sel.marqueeNorm,
                  ),
                  child: Center(
                    child: SelectionFloatingCapsule(
                      selectedText: _sel.currentSelectedText(widget.layout),
                      isUsingOcr: _sel.boxUsedOcr,
                      onTranslate: () => widget.onPassageSelected(
                        _sel.currentSelectedText(widget.layout),
                        openGuideTab: false,
                      ),
                      onExplain: () => widget.onPassageSelected(
                        _sel.currentSelectedText(widget.layout),
                        openGuideTab: true,
                      ),
                      onEnterBoxSelect: _enterMarqueeArmed,
                      onSwitchToOcr: _sel.marqueeNorm != null
                          ? () => _evaluateMarquee(forceOcr: true)
                          : null,
                      onStitchNextPage:
                          canStitchNext ? _stitchNextPage : null,
                      autoStitchedNotice: _autoStitchNoticeText(),
                      onUndoAutoStitch: () => setState(() {
                        _sel.stitchedHead = _sel.stitchedTail = null;
                        _sel.autoStitchedPrevPage =
                            _sel.autoStitchedNextPage = null;
                      }),
                      onDismiss: _clearSelection,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String? _autoStitchNoticeText() {
    if (_sel.autoStitchedNextPage != null) {
      return LingferStrings.autoStitchedNextPage(_sel.autoStitchedNextPage!);
    }
    if (_sel.autoStitchedPrevPage != null) {
      return LingferStrings.autoStitchedPrevPage(_sel.autoStitchedPrevPage!);
    }
    return null;
  }

  Future<void> _stitchNextPage() async {
    final head = await widget.onFetchNextPageHead();
    if (mounted && head != null && head.text.isNotEmpty) {
      setState(() => _sel.stitchedTail = head.text);
    }
  }
}
