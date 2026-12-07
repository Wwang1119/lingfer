import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import '../../../app/strings.dart';
import '../../importer/domain/pdf_page_layout.dart';
import '../../importer/domain/pdf_paragraph_extractor.dart';
import 'pdf_crop_ocr_helper.dart';
import 'pdf_handle_geometry.dart';

/// Explicit PDF selection state machine (`V2.6` + `V2.6.1` marquee & handle fixes).
enum PdfSelectMode { idle, wordRange, marqueeArmed, marqueeDragging }

enum PdfActiveDragKind {
  none,
  startHandle,
  endHandle,
  newMarquee,
  cornerHandle,
}

class PdfPageSelectionState {
  PdfSelectMode mode = PdfSelectMode.idle;
  PdfActiveDragKind dragKind = PdfActiveDragKind.none;
  PdfMarqueeCorner? activeCorner;

  int? rangeStart;
  int? rangeEnd;
  int lockedColumn = 0;
  String? stitchedHead;
  int? autoStitchedPrevPage;
  String? stitchedTail;
  int? autoStitchedNextPage;
  String? stitchedPreviewSnippet;

  Rect? marqueeNorm;
  Offset? marqueeAnchorNorm;
  String boxExtractedText = '';
  bool boxUsedOcr = false;
  bool isEvaluatingBox = false;
  bool isStitchingNext = false;

  bool get hasActiveState => mode != PdfSelectMode.idle;

  /// Only locks outer page scrolling during an active finger drag OR while waiting
  /// to draw the initial marquee rectangle (`marqueeNorm == null`).
  /// Once a marquee box is drawn (`marqueeNorm != null`), outer scroll is NOT locked
  /// and tapping anywhere outside the 4 corner knobs cancels cleanly!
  bool get locksOuterScroll =>
      dragKind != PdfActiveDragKind.none ||
      (mode == PdfSelectMode.marqueeArmed && marqueeNorm == null);

  bool get showArmedMarqueeBanner =>
      mode == PdfSelectMode.marqueeArmed && marqueeNorm == null;

  bool get showSelectionCapsule =>
      (mode == PdfSelectMode.wordRange &&
          rangeStart != null &&
          rangeEnd != null) ||
      (mode == PdfSelectMode.marqueeArmed && marqueeNorm != null);

  bool get isBoxSelectMode =>
      mode == PdfSelectMode.marqueeArmed ||
      mode == PdfSelectMode.marqueeDragging;

  String currentSelectedText(PdfPageLayoutData? layout) {
    if (isBoxSelectMode) {
      return boxExtractedText;
    }
    if (layout == null || rangeStart == null || rangeEnd == null) return '';
    var text = layout.extractTextForRange(rangeStart!, rangeEnd!);
    if (stitchedHead != null && stitchedHead!.isNotEmpty) {
      text = '${stitchedHead!} $text'.trim();
    }
    if (stitchedTail != null && stitchedTail!.isNotEmpty) {
      text = '$text ${stitchedTail!}'.trim();
    }
    return text;
  }

  void clear() {
    mode = PdfSelectMode.idle;
    dragKind = PdfActiveDragKind.none;
    activeCorner = null;
    rangeStart = rangeEnd = null;
    stitchedHead = null;
    autoStitchedPrevPage = null;
    stitchedTail = null;
    autoStitchedNextPage = null;
    stitchedPreviewSnippet = null;
    marqueeNorm = null;
    marqueeAnchorNorm = null;
    boxExtractedText = '';
    boxUsedOcr = false;
    isEvaluatingBox = false;
    isStitchingNext = false;
  }

  void enterMarqueeArmed() {
    clear();
    mode = PdfSelectMode.marqueeArmed;
  }

  void selectParagraph(PdfParagraphSelection paraSel) {
    clear();
    mode = PdfSelectMode.wordRange;
    rangeStart = paraSel.startWordIndex;
    rangeEnd = paraSel.endWordIndex;
    lockedColumn = paraSel.columnIndex;
  }

  void applyNextPageStitch({
    required int nextPageNumber,
    required String nextHeadText,
  }) {
    final clean = nextHeadText.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.isEmpty) return;
    stitchedTail = clean;
    autoStitchedNextPage = nextPageNumber;
    stitchedPreviewSnippet =
        clean.length <= 24 ? clean : '${clean.substring(0, 24)}…';
  }

  /// Returns `true` ONLY when pointer-down actually grabbed a teardrop handle,
  /// a marquee corner handle, or began drawing the initial marquee box.
  /// Tapping blank space when `marqueeNorm != null` returns `false` so `onTapUp` cancels!
  bool handlePointerDown(
    Offset local,
    Size pageSize,
    PdfPageLayoutData? layout,
  ) {
    if (mode == PdfSelectMode.wordRange &&
        layout != null &&
        rangeStart != null &&
        rangeEnd != null) {
      final sRect = layout.words[rangeStart!].toPixelRect(pageSize);
      final eRect = layout.words[rangeEnd!].toPixelRect(pageSize);
      if ((local - PdfHandleGeometry.startKnob(sRect)).distance <=
          PdfHandleGeometry.hitRadius) {
        dragKind = PdfActiveDragKind.startHandle;
        return true;
      }
      if ((local - PdfHandleGeometry.endKnob(eRect)).distance <=
          PdfHandleGeometry.hitRadius) {
        dragKind = PdfActiveDragKind.endHandle;
        return true;
      }
      return false;
    }

    if (mode == PdfSelectMode.marqueeArmed) {
      if (marqueeNorm != null) {
        final corner = PdfHandleGeometry.hitTestMarqueeCorner(
          local,
          marqueeNorm!,
          pageSize,
        );
        if (corner != null) {
          activeCorner = corner;
          dragKind = PdfActiveDragKind.cornerHandle;
          mode = PdfSelectMode.marqueeDragging;
          return true;
        }
        // Tapped outside the 4 corners -> return false so onTapUp clears marquee!
        return false;
      }
      marqueeAnchorNorm = Offset(
        (local.dx / pageSize.width).clamp(0.0, 1.0),
        (local.dy / pageSize.height).clamp(0.0, 1.0),
      );
      marqueeNorm = null;
      dragKind = PdfActiveDragKind.newMarquee;
      mode = PdfSelectMode.marqueeDragging;
      return true;
    }
    return false;
  }

  bool handlePointerMove(
    Offset local,
    Size pageSize,
    PdfPageLayoutData? layout,
  ) {
    if (dragKind == PdfActiveDragKind.none) return false;
    final nx = (local.dx / pageSize.width).clamp(0.0, 1.0);
    final ny = (local.dy / pageSize.height).clamp(0.0, 1.0);

    if (dragKind == PdfActiveDragKind.newMarquee && marqueeAnchorNorm != null) {
      marqueeNorm = Rect.fromPoints(marqueeAnchorNorm!, Offset(nx, ny));
      return true;
    }
    if (dragKind == PdfActiveDragKind.cornerHandle &&
        marqueeNorm != null &&
        activeCorner != null) {
      marqueeNorm = PdfHandleGeometry.resizeMarqueeCorner(
        currentNorm: marqueeNorm!,
        corner: activeCorner!,
        pointerNorm: Offset(nx, ny),
      );
      return true;
    }
    if (layout == null) return false;
    final isStart = dragKind == PdfActiveDragKind.startHandle;
    final snapped = PdfCropOcrHelper.snapHandleToWord(
      localPos: local,
      pageSize: pageSize,
      layout: layout,
      isStartHandle: isStart,
    );
    if (snapped == null) return false;
    undoAutoStitch();
    if (isStart) {
      rangeStart = math.min(snapped, rangeEnd ?? snapped);
    } else if (dragKind == PdfActiveDragKind.endHandle) {
      rangeEnd = math.max(snapped, rangeStart ?? snapped);
    }
    return true;
  }

  /// Finalizes drag on pointer up. If user tapped in `marqueeArmed` without dragging
  /// a box (`< 14px`), immediately exits marquee mode (`cancelledByTap = true`) instead of trapping!
  ({bool needsEval, bool cancelledByTap}) handlePointerUp(Size pageSize) {
    final finished = dragKind;
    dragKind = PdfActiveDragKind.none;
    activeCorner = null;
    if (finished == PdfActiveDragKind.newMarquee) {
      final wPx = (marqueeNorm?.width ?? 0) * pageSize.width;
      final hPx = (marqueeNorm?.height ?? 0) * pageSize.height;
      if (marqueeNorm == null || wPx < 14.0 || hPx < 14.0) {
        clear();
        return (needsEval: false, cancelledByTap: true);
      }
      mode = PdfSelectMode.marqueeArmed;
      return (needsEval: true, cancelledByTap: false);
    }
    if (finished == PdfActiveDragKind.cornerHandle && marqueeNorm != null) {
      mode = PdfSelectMode.marqueeArmed;
      return (needsEval: true, cancelledByTap: false);
    }
    return (needsEval: false, cancelledByTap: false);
  }

  Future<void> evaluateMarquee({
    required PdfPageLayoutData? layout,
    required Uint8List? pagePngBytes,
  }) async {
    final norm = marqueeNorm;
    if (norm == null) return;
    final res = await PdfCropOcrHelper.evaluateBoxSelection(
      normalizedRect: norm,
      layout: layout,
      pagePngBytes: pagePngBytes,
    );
    boxExtractedText = res.text;
    boxUsedOcr = res.usedOcr;
  }

  /// Shows `＋ 接上下一页首段` strictly when selection reaches the end of the
  /// ENTIRE page's non-furniture body reading order (e.g. bottom of right column
  /// on a 2-column paper, NEVER bottom of left column or mid-page sub-columns).
  bool canStitchNext({
    required PdfPageLayoutData? layout,
    required int pageIndex,
    required int totalPages,
  }) {
    if (layout == null ||
        mode != PdfSelectMode.wordRange ||
        rangeEnd == null ||
        rangeEnd! >= layout.words.length ||
        pageIndex + 1 >= totalPages ||
        stitchedTail != null) {
      return false;
    }
    final lastBodyIdx = layout.words.lastIndexWhere((w) => !w.isPageFurniture);
    if (lastBodyIdx < 0) return false;
    return rangeEnd! >= math.max(0, lastBodyIdx - 1);
  }

  String? get autoStitchedNoticeText {
    if (autoStitchedNextPage != null) {
      return LingferStrings.stitchedNextPagePreview(
        autoStitchedNextPage!,
        stitchedPreviewSnippet ?? '',
      );
    }
    if (autoStitchedPrevPage != null) {
      return LingferStrings.autoStitchedPrevPage(autoStitchedPrevPage!);
    }
    return null;
  }

  void undoAutoStitch() {
    stitchedHead = stitchedTail = null;
    autoStitchedPrevPage = autoStitchedNextPage = null;
    stitchedPreviewSnippet = null;
  }

  Future<bool> tryAutoStitchAdjacentPages({
    required PdfParagraphSelection paraSel,
    required int pageIndex,
    required int totalPages,
    required Future<PdfParagraphSelection?> Function() onFetchPrevPageTail,
    required Future<PdfParagraphSelection?> Function() onFetchNextPageHead,
  }) async {
    var mutated = false;
    if (paraSel.touchesPageEnd && pageIndex + 1 < totalPages) {
      final nextHead = await onFetchNextPageHead();
      if (mode == PdfSelectMode.wordRange &&
          nextHead != null &&
          PdfParagraphExtractor.shouldAutoAppendNextHead(
            currentParagraphText: paraSel.text,
            nextHeadText: nextHead.text,
          )) {
        applyNextPageStitch(
          nextPageNumber: pageIndex + 2,
          nextHeadText: nextHead.text,
        );
        mutated = true;
      }
    }
    if (paraSel.reachedColumnTop && pageIndex > 0) {
      final prevTail = await onFetchPrevPageTail();
      if (mode == PdfSelectMode.wordRange &&
          prevTail != null &&
          PdfParagraphExtractor.shouldAutoAppendNextHead(
            currentParagraphText: prevTail.text,
            nextHeadText: paraSel.text,
          )) {
        stitchedHead = prevTail.text;
        autoStitchedPrevPage = pageIndex;
        mutated = true;
      }
    }
    return mutated;
  }
}
