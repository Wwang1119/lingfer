import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show ScaffoldMessenger, SnackBar, SnackBarBehavior;
import 'package:flutter/services.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../importer/domain/pdf_page_layout.dart';
import '../domain/pdf_page_gloss_controller.dart';
import '../domain/pdf_selection_state.dart';
import 'pdf_pure_marks_painter.dart';
import 'pdf_selection_overlay_widgets.dart';

/// Per-page interactive PDF surface inside the continuous document-wide zoom stream (`V2.7.0`).
/// Rendered directly at document-scaled dimensions `(pageSize)` so teardrop handles, marquee knobs,
/// and the floating capsule remain crisp 1x screen size while all pages zoom and pan in unison.
class PdfInteractivePageSurface extends StatefulWidget {
  const PdfInteractivePageSurface({
    required this.pageIndex,
    required this.totalPages,
    required this.pageSize,
    required this.visibleLeftInPage,
    required this.visibleTopInPage,
    required this.visibleWidth,
    required this.pngBytes,
    required this.layout,
    required this.overlays,
    required this.selectedWordIndex,
    required this.onSelectionDragChanged,
    required this.onActiveSelectionChanged,
    required this.onDoubleTapLocal,
    required this.onTapLocal,
    required this.onPassageSelected,
    required this.onFetchPrevPageTail,
    required this.onFetchNextPageHead,
    super.key,
  });

  final int pageIndex;
  final int totalPages;
  final Size pageSize;
  final double visibleLeftInPage;
  final double visibleTopInPage;
  final double visibleWidth;
  final Uint8List? pngBytes;
  final PdfPageLayoutData? layout;
  final List<PdfWordOverlayItem> overlays;
  final int? selectedWordIndex;
  final ValueChanged<bool> onSelectionDragChanged;
  final void Function(bool active, VoidCallback clearSelection)
      onActiveSelectionChanged;
  final ValueChanged<Offset> onDoubleTapLocal;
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
  final PdfPageSelectionState _sel = PdfPageSelectionState();
  Offset? _doubleTapLocal;

  final Set<int> _downPointers = <int>{};
  Timer? _longPressTimer;
  Offset? _pressDownPos;
  bool _suppressNextTapUp = false;

  @override
  void dispose() {
    _longPressTimer?.cancel();
    if (_sel.hasActiveState) {
      widget.onSelectionDragChanged(false);
    }
    super.dispose();
  }

  void _syncHostSelectionLocks() {
    widget.onSelectionDragChanged(_sel.locksOuterScroll);
    widget.onActiveSelectionChanged(_sel.hasActiveState, _clearSelection);
  }

  void _clearSelection() {
    if (!mounted) return;
    setState(_sel.clear);
    _syncHostSelectionLocks();
  }

  void _enterMarqueeArmed() {
    setState(_sel.enterMarqueeArmed);
    _syncHostSelectionLocks();
  }

  void _handleDoubleTap() {
    if (_sel.mode != PdfSelectMode.idle) return;
    final fallback = Offset(
      widget.visibleLeftInPage + widget.visibleWidth * 0.5,
      widget.pageSize.height * 0.4,
    );
    widget.onDoubleTapLocal(_doubleTapLocal ?? fallback);
  }

  void _onPointerDown(PointerDownEvent e) {
    _downPointers.add(e.pointer);
    _suppressNextTapUp = false;
    final local = e.localPosition;
    if (_downPointers.length == 1 &&
        _sel.handlePointerDown(local, widget.pageSize, widget.layout)) {
      _suppressNextTapUp = true;
      _syncHostSelectionLocks();
      return;
    }
    if (_downPointers.length >= 2 || _sel.isBoxSelectMode) {
      _longPressTimer?.cancel();
      return;
    }
    _pressDownPos = local;
    _longPressTimer?.cancel();
    _longPressTimer = Timer(const Duration(milliseconds: 350), () {
      if (!mounted || _downPointers.length != 1) return;
      _activateLongPressSelection(local);
    });
  }

  void _onPointerMove(PointerMoveEvent e) {
    if (_pressDownPos != null &&
        (e.localPosition - _pressDownPos!).distance > 10.0) {
      _longPressTimer?.cancel();
      _pressDownPos = null;
    }
    if (_sel.handlePointerMove(e.localPosition, widget.pageSize, widget.layout)) {
      setState(() {});
    }
  }

  Future<void> _onPointerUpOrCancel(int pointer) async {
    _downPointers.remove(pointer);
    _longPressTimer?.cancel();
    _pressDownPos = null;
    final up = _sel.handlePointerUp(widget.pageSize);
    _syncHostSelectionLocks();
    if (up.cancelledByTap) {
      _suppressNextTapUp = true;
      setState(() {});
      return;
    }
    if (up.needsEval) {
      setState(() => _sel.isEvaluatingBox = true);
      await _sel.evaluateMarquee(
        layout: widget.layout,
        pagePngBytes: widget.pngBytes,
      );
      if (mounted) {
        setState(() => _sel.isEvaluatingBox = false);
      }
    }
  }

  void _activateLongPressSelection(Offset localPos) {
    _suppressNextTapUp = true;
    final layout = widget.layout;
    final hitIdx = (layout == null || layout.words.isEmpty)
        ? null
        : layout.hitTestWordIndex(localPos, widget.pageSize);
    if (layout == null || hitIdx == null) {
      HapticFeedback.lightImpact();
      return;
    }
    HapticFeedback.selectionClick();
    final paraSel = layout.extractParagraphForWord(hitIdx);
    setState(() => _sel.selectParagraph(paraSel));
    _syncHostSelectionLocks();
    unawaited(
      _sel
          .tryAutoStitchAdjacentPages(
            paraSel: paraSel,
            pageIndex: widget.pageIndex,
            totalPages: widget.totalPages,
            onFetchPrevPageTail: widget.onFetchPrevPageTail,
            onFetchNextPageHead: widget.onFetchNextPageHead,
          )
          .then((mutated) {
        if (mutated && mounted) setState(() {});
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final canStitchNext = _sel.canStitchNext(
      layout: widget.layout,
      pageIndex: widget.pageIndex,
      totalPages: widget.totalPages,
    );
    final clampedLeft = widget.visibleLeftInPage
        .clamp(0.0, math.max(0.0, widget.pageSize.width - 80.0));
    final availW = math.max(
      120.0,
      math.min(widget.visibleWidth, widget.pageSize.width - clampedLeft),
    );

    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        Positioned.fill(
          child: Listener(
            onPointerDown: _onPointerDown,
            onPointerMove: _onPointerMove,
            onPointerUp: (e) => _onPointerUpOrCancel(e.pointer),
            onPointerCancel: (e) => _onPointerUpOrCancel(e.pointer),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onDoubleTapDown: (d) => _doubleTapLocal = d.localPosition,
              onDoubleTap: _handleDoubleTap,
              onTapUp: (d) {
                if (_suppressNextTapUp) {
                  _suppressNextTapUp = false;
                  return;
                }
                if (_sel.mode != PdfSelectMode.idle) {
                  _clearSelection();
                  return;
                }
                widget.onTapLocal(d.localPosition, widget.pageSize);
              },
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
          ),
        ),
        if (_sel.showArmedMarqueeBanner)
          Positioned(
            left: clampedLeft + 12,
            width: math.max(100.0, availW - 24),
            top: (widget.visibleTopInPage + 12.0)
                .clamp(12.0, math.max(12.0, widget.pageSize.height - 52.0)),
            child: Center(
              child: PdfArmedMarqueeBanner(
                palette: palette,
                onCancel: _clearSelection,
              ),
            ),
          ),
        if (_sel.showSelectionCapsule)
          PdfUnscaledCapsuleLayer(
            pageSize: widget.pageSize,
            visibleLeftInPage: widget.visibleLeftInPage,
            visibleTopInPage: widget.visibleTopInPage,
            visibleWidth: widget.visibleWidth,
            layout: widget.layout,
            selection: _sel,
            canStitchNext: canStitchNext,
            onPassageSelected: widget.onPassageSelected,
            onEnterBoxSelect: _enterMarqueeArmed,
            onStitchNextPage: _stitchNextPage,
            onUndoAutoStitch: () => setState(_sel.undoAutoStitch),
            onDismiss: _clearSelection,
          ),
      ],
    );
  }

  Future<void> _stitchNextPage() async {
    setState(() => _sel.isStitchingNext = true);
    final head = await widget.onFetchNextPageHead();
    if (!mounted) return;
    final headText = head?.text.trim() ?? '';
    if (headText.isNotEmpty) {
      HapticFeedback.mediumImpact();
      setState(() {
        _sel.isStitchingNext = false;
        _sel.applyNextPageStitch(
          nextPageNumber: widget.pageIndex + 2,
          nextHeadText: headText,
        );
      });
      return;
    }
    setState(() => _sel.isStitchingNext = false);
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(LingferStrings.stitchNextPageEmptyToast),
          behavior: SnackBarBehavior.floating,
          duration: Duration(milliseconds: 1600),
        ),
      );
  }
}
