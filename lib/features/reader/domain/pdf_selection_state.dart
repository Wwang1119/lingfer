import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import '../../../app/strings.dart';
import '../../importer/domain/pdf_page_layout.dart';
import 'pdf_crop_ocr_helper.dart';
import 'pdf_handle_geometry.dart';

/// Explicit PDF selection state machine (`V2.6 P0-3` / `R6`, `R7`, `R9`).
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

  Rect? marqueeNorm;
  Offset? marqueeAnchorNorm;
  String boxExtractedText = '';
  bool boxUsedOcr = false;

  bool get locksOuterScroll =>
      dragKind != PdfActiveDragKind.none ||
      mode == PdfSelectMode.marqueeArmed ||
      mode == PdfSelectMode.marqueeDragging;

  bool get showSelectionCapsule =>
      (mode == PdfSelectMode.wordRange &&
          rangeStart != null &&
          rangeEnd != null) ||
      (mode == PdfSelectMode.marqueeArmed && marqueeNorm != null);

  String currentSelectedText(PdfPageLayoutData? layout) {
    if (mode == PdfSelectMode.marqueeArmed ||
        mode == PdfSelectMode.marqueeDragging) {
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
    marqueeNorm = null;
    marqueeAnchorNorm = null;
    boxExtractedText = '';
    boxUsedOcr = false;
  }

  void enterMarqueeArmed() {
    mode = PdfSelectMode.marqueeArmed;
    dragKind = PdfActiveDragKind.none;
    activeCorner = null;
    rangeStart = rangeEnd = null;
    stitchedHead = null;
    autoStitchedPrevPage = null;
    stitchedTail = null;
    autoStitchedNextPage = null;
    marqueeNorm = null;
    boxExtractedText = '';
    boxUsedOcr = false;
  }

  void selectParagraph(PdfParagraphSelection paraSel) {
    mode = PdfSelectMode.wordRange;
    marqueeNorm = null;
    stitchedHead = null;
    autoStitchedPrevPage = null;
    stitchedTail = null;
    autoStitchedNextPage = null;
    rangeStart = paraSel.startWordIndex;
    rangeEnd = paraSel.endWordIndex;
    lockedColumn = paraSel.columnIndex;
  }

  /// Returns `true` if pointer-down hit a handle or started a marquee stroke.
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
        }
        return true;
      }
      marqueeAnchorNorm = Offset(
        (local.dx / pageSize.width).clamp(0.0, 1.0),
        (local.dy / pageSize.height).clamp(0.0, 1.0),
      );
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
    final snapped = PdfCropOcrHelper.nearestWordInColumn(
      localPos: local,
      pageSize: pageSize,
      layout: layout,
      lockedColumn: lockedColumn,
    );
    if (snapped == null) return false;
    stitchedHead = null;
    autoStitchedPrevPage = null;
    stitchedTail = null;
    autoStitchedNextPage = null;
    if (dragKind == PdfActiveDragKind.startHandle) {
      rangeStart = math.min(snapped, rangeEnd ?? snapped);
    } else if (dragKind == PdfActiveDragKind.endHandle) {
      rangeEnd = math.max(snapped, rangeStart ?? snapped);
    }
    return true;
  }

  /// Returns `true` if marquee box finished dragging and needs evaluation.
  bool handlePointerUp() {
    final finished = dragKind;
    dragKind = PdfActiveDragKind.none;
    activeCorner = null;
    if ((finished == PdfActiveDragKind.newMarquee ||
            finished == PdfActiveDragKind.cornerHandle) &&
        marqueeNorm != null) {
      mode = PdfSelectMode.marqueeArmed;
      return true;
    }
    return false;
  }

  Future<void> evaluateMarquee({
    required PdfPageLayoutData? layout,
    required Uint8List? pagePngBytes,
    required bool forceOcr,
  }) async {
    final norm = marqueeNorm;
    if (norm == null) return;
    final res = await PdfCropOcrHelper.evaluateBoxSelection(
      normalizedRect: norm,
      layout: layout,
      pagePngBytes: pagePngBytes,
      forceOcr: forceOcr,
    );
    boxExtractedText = res.text;
    boxUsedOcr = res.usedOcr;
  }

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
    final endBox = layout.words[rangeEnd!];
    final lastBodyIdx = layout.words.lastIndexWhere((w) => !w.isPageFurniture);
    final lastColIdx = layout.words.lastIndexWhere(
      (w) => w.columnIndex == endBox.columnIndex && !w.isPageFurniture,
    );
    final isLastOfCol = lastColIdx >= 0 && rangeEnd == lastColIdx;
    return isLastOfCol || (lastBodyIdx >= 0 && rangeEnd! >= lastBodyIdx);
  }

  String? get autoStitchedNoticeText {
    if (autoStitchedNextPage != null) {
      return LingferStrings.autoStitchedNextPage(autoStitchedNextPage!);
    }
    if (autoStitchedPrevPage != null) {
      return LingferStrings.autoStitchedPrevPage(autoStitchedPrevPage!);
    }
    return null;
  }

  void undoAutoStitch() {
    stitchedHead = stitchedTail = null;
    autoStitchedPrevPage = autoStitchedNextPage = null;
  }
}
