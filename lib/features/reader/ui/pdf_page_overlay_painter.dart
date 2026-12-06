import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/cupertino.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../importer/domain/pdf_page_layout.dart';
import '../domain/pdf_crop_ocr_helper.dart';
import '../domain/pdf_page_gloss_controller.dart';
import 'pdf_pure_marks_painter.dart';
import 'selection_floating_capsule.dart';

enum _DragTarget { none, startHandle, endHandle, marqueeBox }

/// Per-page interactive PDF surface (`Stage G2`, Sections 4.1, 4.2, 5.2):
/// - Owns per-page `InteractiveViewer` + double-tap zoom (never leaks zoom across pages).
/// - Paints ONLY stable marks (soft tint, thin underline, amber revisit dots — zero inline Chinese per Law 1 & Law 2).
/// - Supports 350ms long-press paragraph selection with column-clamped dual teardrop handles,
///   `[⬚ 框选]` marquee box with `<3` words offline OCR fallback, and cross-page stitch.
class PdfInteractivePageSurface extends StatefulWidget {
  const PdfInteractivePageSurface({
    required this.pageIndex,
    required this.totalPages,
    required this.dimension,
    required this.pngBytes,
    required this.layout,
    required this.overlays,
    required this.selectedWordIndex,
    required this.longPressOpensDirectDrawer,
    required this.onZoomChanged,
    required this.onTapLocal,
    required this.onPassageSelected,
    required this.onFetchNextPageFirstParagraph,
    super.key,
  });

  final int pageIndex;
  final int totalPages;
  final PdfPageDimension dimension;
  final Uint8List? pngBytes;
  final PdfPageLayoutData? layout;
  final List<PdfWordOverlayItem> overlays;
  final int? selectedWordIndex;
  final bool longPressOpensDirectDrawer;
  final ValueChanged<bool> onZoomChanged;
  final void Function(Offset localPos, Size renderedSize) onTapLocal;
  final void Function(String selectedText, {required bool openGuideTab})
      onPassageSelected;
  final Future<String> Function() onFetchNextPageFirstParagraph;

  @override
  State<PdfInteractivePageSurface> createState() =>
      _PdfInteractivePageSurfaceState();
}

class _PdfInteractivePageSurfaceState extends State<PdfInteractivePageSurface> {
  final TransformationController _zoomCtrl = TransformationController();
  bool _isZoomed = false;
  Offset? _doubleTapLocal;

  // Selection state (word range OR marquee box)
  int? _rangeStart;
  int? _rangeEnd;
  int _lockedColumn = 0;
  String? _stitchedTail;
  Rect? _marqueeNorm;
  String _boxExtractedText = '';
  bool _boxUsedOcr = false;

  // Pointer & 350ms long-press tracking
  final Set<int> _downPointers = <int>{};
  Timer? _longPressTimer;
  Offset? _pressDownPos;
  _DragTarget _activeDrag = _DragTarget.none;
  Offset? _marqueeAnchorNorm;

  @override
  void initState() {
    super.initState();
    _zoomCtrl.addListener(_handleZoomMatrix);
  }

  void _handleZoomMatrix() {
    final z = _zoomCtrl.value.getMaxScaleOnAxis() > 1.03;
    if (z != _isZoomed) {
      setState(() => _isZoomed = z);
      widget.onZoomChanged(z);
    }
  }

  @override
  void dispose() {
    _longPressTimer?.cancel();
    _zoomCtrl.removeListener(_handleZoomMatrix);
    _zoomCtrl.dispose();
    super.dispose();
  }

  bool get _hasSelection =>
      (_rangeStart != null && _rangeEnd != null) || _marqueeNorm != null;

  String _currentSelectedText() {
    if (_marqueeNorm != null) return _boxExtractedText;
    final layout = widget.layout;
    if (layout == null || _rangeStart == null || _rangeEnd == null) return '';
    final base = layout.extractTextForRange(_rangeStart!, _rangeEnd!);
    if (_stitchedTail != null && _stitchedTail!.isNotEmpty) {
      return '$base ${_stitchedTail!}'.trim();
    }
    return base;
  }

  void _clearSelection() => setState(() {
        _rangeStart = _rangeEnd = null;
        _stitchedTail = null;
        _marqueeNorm = null;
        _boxExtractedText = '';
        _boxUsedOcr = false;
        _activeDrag = _DragTarget.none;
      });

  void _handleDoubleTap(Size pageSize) {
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
    if (_downPointers.length >= 2) {
      _longPressTimer?.cancel();
      return;
    }
    final local = e.localPosition;

    // Check handle hit targets (>= 28x28dp) when word range is active
    final layout = widget.layout;
    if (layout != null && _rangeStart != null && _rangeEnd != null) {
      final sRect = layout.words[_rangeStart!].toPixelRect(pageSize);
      final eRect = layout.words[_rangeEnd!].toPixelRect(pageSize);
      final startHandle = Offset(sRect.left, sRect.bottom + 8);
      final endHandle = Offset(eRect.right, eRect.bottom + 8);
      if ((local - startHandle).distance <= 24) {
        _activeDrag = _DragTarget.startHandle;
        return;
      }
      if ((local - endHandle).distance <= 24) {
        _activeDrag = _DragTarget.endHandle;
        return;
      }
    }

    if (_marqueeNorm != null) {
      _activeDrag = _DragTarget.marqueeBox;
      _marqueeAnchorNorm = Offset(
        (local.dx / pageSize.width).clamp(0.0, 1.0),
        (local.dy / pageSize.height).clamp(0.0, 1.0),
      );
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

    if (_activeDrag == _DragTarget.marqueeBox && _marqueeAnchorNorm != null) {
      final nx = (e.localPosition.dx / pageSize.width).clamp(0.0, 1.0);
      final ny = (e.localPosition.dy / pageSize.height).clamp(0.0, 1.0);
      setState(() {
        _marqueeNorm = Rect.fromPoints(_marqueeAnchorNorm!, Offset(nx, ny));
      });
      return;
    }

    final layout = widget.layout;
    if (layout == null || _activeDrag == _DragTarget.none) return;
    final snapped = PdfCropOcrHelper.nearestWordInColumn(
      localPos: e.localPosition,
      pageSize: pageSize,
      layout: layout,
      lockedColumn: _lockedColumn,
    );
    if (snapped == null) return;

    setState(() {
      _stitchedTail = null;
      if (_activeDrag == _DragTarget.startHandle) {
        _rangeStart = math.min(snapped, _rangeEnd ?? snapped);
      } else if (_activeDrag == _DragTarget.endHandle) {
        _rangeEnd = math.max(snapped, _rangeStart ?? snapped);
      }
    });
  }

  Future<void> _onPointerUpOrCancel(int pointer) async {
    _downPointers.remove(pointer);
    _longPressTimer?.cancel();
    _pressDownPos = null;
    final finishedDrag = _activeDrag;
    _activeDrag = _DragTarget.none;

    if (finishedDrag == _DragTarget.marqueeBox && _marqueeNorm != null) {
      await _evaluateMarqueeBox(forceOcr: false);
    }
  }

  void _activateLongPressSelection(Offset localPos, Size pageSize) {
    final layout = widget.layout;
    final hitIdx = (layout == null || layout.words.isEmpty)
        ? null
        : layout.hitTestWordIndex(localPos, pageSize);
    if (layout == null || hitIdx == null) {
      _enterMarqueeAround(localPos, pageSize);
      return;
    }
    final paraSel = layout.extractParagraphForWord(hitIdx);
    setState(() {
      _marqueeNorm = null;
      _stitchedTail = null;
      _rangeStart = paraSel.startWordIndex;
      _rangeEnd = paraSel.endWordIndex;
      _lockedColumn = paraSel.columnIndex;
    });
    if (widget.longPressOpensDirectDrawer && paraSel.text.isNotEmpty) {
      widget.onPassageSelected(paraSel.text, openGuideTab: false);
    }
  }

  Future<void> _enterMarqueeAround(Offset localPos, Size pageSize) async {
    final cx = (localPos.dx / pageSize.width).clamp(0.15, 0.85);
    final cy = (localPos.dy / pageSize.height).clamp(0.12, 0.88);
    setState(() {
      _rangeStart = null;
      _rangeEnd = null;
      _marqueeNorm = Rect.fromCenter(center: Offset(cx, cy), width: 0.44, height: 0.16);
    });
    await _evaluateMarqueeBox(forceOcr: false);
  }

  Future<void> _evaluateMarqueeBox({required bool forceOcr}) async {
    final norm = _marqueeNorm;
    if (norm == null) return;
    final res = await PdfCropOcrHelper.evaluateBoxSelection(
      normalizedRect: norm,
      layout: widget.layout,
      pagePngBytes: widget.pngBytes,
      forceOcr: forceOcr,
    );
    if (mounted) {
      setState(() {
        _boxExtractedText = res.text;
        _boxUsedOcr = res.usedOcr;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final layout = widget.layout;
    final canStitchNext = layout != null &&
        _rangeEnd != null &&
        _rangeEnd! >= layout.words.length - 1 &&
        widget.pageIndex + 1 < widget.totalPages &&
        _stitchedTail == null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        AspectRatio(
          aspectRatio: widget.dimension.aspectRatio,
          child: LayoutBuilder(
            builder: (_, constraints) => _buildZoomableSurface(
              Size(constraints.maxWidth, constraints.maxHeight),
              palette,
              canStitchNext,
            ),
          ),
        ),
        const SizedBox(height: LingferTokens.space4),
        Text(
          '${widget.pageIndex + 1} / ${widget.totalPages}',
          style: TextStyle(
            color: palette.inkSecondary,
            fontSize: LingferTokens.fontSizeGloss,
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
      panEnabled: _isZoomed && _activeDrag == _DragTarget.none,
      scaleEnabled: _activeDrag == _DragTarget.none,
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
            if (_hasSelection) {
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
                  rangeStart: _rangeStart,
                  rangeEnd: _rangeEnd,
                  marqueeNorm: _marqueeNorm,
                  palette: palette,
                ),
              ),
              if (_hasSelection)
                Positioned(
                  left: 8,
                  right: 8,
                  top: PdfCropOcrHelper.computeCapsuleTopOffset(
                    pageSize: pageSize,
                    layout: widget.layout,
                    rangeStart: _rangeStart,
                    marqueeNorm: _marqueeNorm,
                  ),
                  child: Center(
                    child: SelectionFloatingCapsule(
                      selectedText: _currentSelectedText(),
                      isUsingOcr: _boxUsedOcr,
                      onTranslate: () => widget.onPassageSelected(
                        _currentSelectedText(),
                        openGuideTab: false,
                      ),
                      onExplain: () => widget.onPassageSelected(
                        _currentSelectedText(),
                        openGuideTab: true,
                      ),
                      onEnterBoxSelect: () => _enterMarqueeAround(
                        Offset(pageSize.width * 0.5, pageSize.height * 0.4),
                        pageSize,
                      ),
                      onSwitchToOcr: _marqueeNorm != null
                          ? () => _evaluateMarqueeBox(forceOcr: true)
                          : null,
                      onStitchNextPage: canStitchNext
                          ? () async {
                              final tail =
                                  await widget.onFetchNextPageFirstParagraph();
                              if (mounted && tail.isNotEmpty) {
                                setState(() => _stitchedTail = tail);
                              }
                            }
                          : null,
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
}
