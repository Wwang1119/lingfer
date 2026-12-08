import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../../importer/domain/pdf_page_layout.dart';
import 'pdf_handle_geometry.dart';

class PdfMarqueeExtractionResult {
  const PdfMarqueeExtractionResult({
    required this.text,
    required this.usedOcr,
  });

  final String text;
  final bool usedOcr;
}

class _VisualLineBand {
  _VisualLineBand(this.lineIndex);

  final int lineIndex;
  final List<int> wordIndices = <int>[];
  double minX = 1.0;
  double maxX = 0.0;
  double minY = 1.0;
  double maxY = 0.0;

  double get centerY => (minY + maxY) * 0.5;
}

/// Crops a normalized `[0..1]` region out of a rendered PDF page PNG and runs
/// offline on-device OCR via `lingfer/vision_ocr`, plus free-flowing handle word snapping.
abstract final class PdfCropOcrHelper {
  static const MethodChannel _ocrChannel = MethodChannel('lingfer/vision_ocr');

  static bool needsAutoOcrFallback(String extractedBoxText) {
    final trimmed = extractedBoxText.trim();
    if (trimmed.isEmpty) return true;
    final alphaWords = RegExp(r'[A-Za-z]{2,}').allMatches(trimmed).length;
    return alphaWords < 3;
  }

  static double computeZoomedCapsuleTopOffset({
    required ui.Size pageSize,
    required double zoomScale,
    required double zoomTranslateY,
    required PdfPageLayoutData? layout,
    required int? rangeStart,
    required ui.Rect? marqueeNorm,
  }) {
    double anchorY = 0.25;
    if (marqueeNorm != null) {
      anchorY = marqueeNorm.top;
    } else if (layout != null &&
        rangeStart != null &&
        rangeStart < layout.words.length) {
      anchorY = layout.words[rangeStart].y;
    }
    final screenY = anchorY * pageSize.height * zoomScale + zoomTranslateY;
    final rawTop = screenY - 54.0;
    if (rawTop < 8.0) {
      return (screenY + 28.0 * zoomScale).clamp(8.0, pageSize.height - 92.0);
    }
    return rawTop.clamp(8.0, pageSize.height - 92.0);
  }

  /// Free-flowing page-wide word snapping for teardrop handles:
  /// - Offsets finger Y by handle stem/knob height so dragging tracks the target text line directly.
  /// - Matches any line in the same visual horizontal strip (`[minX - 0.08, maxX + 0.08]`) regardless of
  ///   `columnIndex` sub-blocks, allowing handles to cross mid-page formulas/headings and switch columns freely.
  static int? snapHandleToWord({
    required ui.Offset localPos,
    required ui.Size pageSize,
    required PdfPageLayoutData layout,
    required bool isStartHandle,
  }) {
    if (layout.words.isEmpty || pageSize.width <= 0 || pageSize.height <= 0) {
      return null;
    }
    const handleOffsetPx =
        PdfHandleGeometry.stemGap + PdfHandleGeometry.knobRadius;
    final adjustedDy =
        isStartHandle ? localPos.dy + handleOffsetPx : localPos.dy - handleOffsetPx;
    final nx = (localPos.dx / pageSize.width).clamp(0.0, 1.0);
    final ny = (adjustedDy / pageSize.height).clamp(0.0, 1.0);

    final lineBands = <int, _VisualLineBand>{};
    for (var i = 0; i < layout.words.length; i++) {
      final w = layout.words[i];
      if (w.isPageFurniture) continue;
      final band = lineBands.putIfAbsent(
        w.lineIndex,
        () => _VisualLineBand(w.lineIndex),
      );
      band.wordIndices.add(i);
      if (w.x < band.minX) band.minX = w.x;
      if (w.x + w.w > band.maxX) band.maxX = w.x + w.w;
      if (w.y < band.minY) band.minY = w.y;
      if (w.y + w.h > band.maxY) band.maxY = w.y + w.h;
    }

    _VisualLineBand? bestLine;
    var bestLineDy = double.infinity;
    for (final band in lineBands.values) {
      if (nx >= band.minX - 0.08 && nx <= band.maxX + 0.08) {
        final dy = (ny - band.centerY).abs();
        if (dy < bestLineDy) {
          bestLineDy = dy;
          bestLine = band;
        }
      }
    }

    if (bestLine != null && bestLine.wordIndices.isNotEmpty) {
      final indices = bestLine.wordIndices;
      final firstW = layout.words[indices.first];
      final lastW = layout.words[indices.last];
      if (nx <= firstW.x) return indices.first;
      if (nx >= lastW.x + lastW.w) return indices.last;
      int bestIdx = indices.first;
      var bestDx = double.infinity;
      for (final idx in indices) {
        final w = layout.words[idx];
        final dx = (nx - (w.x + w.w * 0.5)).abs();
        if (dx < bestDx) {
          bestDx = dx;
          bestIdx = idx;
        }
      }
      return bestIdx;
    }

    // Fallback when finger is in wide margin/gutter: snap to nearest non-furniture word on page
    int? bestAny;
    var bestScore = double.infinity;
    for (var i = 0; i < layout.words.length; i++) {
      final w = layout.words[i];
      if (w.isPageFurniture) continue;
      final dy = (ny - (w.y + w.h * 0.5)).abs() * 1.8;
      final dx = (nx - (w.x + w.w * 0.5)).abs() * 0.9;
      final score = dy + dx;
      if (score < bestScore) {
        bestScore = score;
        bestAny = i;
      }
    }
    return bestAny;
  }

  /// Evaluates marquee box strictly from the user's drawn rectangle (`normalizedRect`):
  /// 1. Collects all non-furniture words inside `normalizedRect` (never reliant on page-wide `lineIndex`,
  ///    so merged cross-column lines can NEVER cause lines inside the box to be dropped!).
  /// 2. Splits horizontal X-clusters across any column gutter (`gap > 0.022`) and drops only tiny
  ///    accidental neighbor-column edge slivers (`width < 40%` of primary boxed column width),
  ///    preserving 100% of lines (including 1-word paragraph tails like `lation.`) in the boxed column.
  /// 3. Automatically falls back to cropped offline PNG OCR when `< 2` alphabetic words exist (figures/scans).
  static Future<PdfMarqueeExtractionResult> evaluateBoxSelection({
    required ui.Rect normalizedRect,
    required PdfPageLayoutData? layout,
    required Uint8List? pagePngBytes,
    bool forceOcr = false,
  }) async {
    var coordText = '';
    if (!forceOcr && layout != null && layout.words.isNotEmpty) {
      final hits = <PdfWordBox>[];
      for (final w in layout.words) {
        if (w.isPageFurniture) continue;
        final cx = w.x + w.w * 0.5;
        final cy = w.y + w.h * 0.5;
        if (cx >= normalizedRect.left &&
            cx <= normalizedRect.right &&
            cy >= normalizedRect.top - w.h * 0.25 &&
            cy <= normalizedRect.bottom + w.h * 0.25) {
          hits.add(w);
        }
      }

      if (hits.isNotEmpty) {
        final kept = _filterStrayGutterSlivers(hits);
        // Cluster kept words into top-to-bottom visual rows and sort left-to-right per row
        kept.sort((a, b) {
          final ay = a.y + a.h * 0.5;
          final by = b.y + b.h * 0.5;
          final tol = math.max(a.h, b.h) * 0.55;
          return (ay - by).abs() <= tol ? a.x.compareTo(b.x) : ay.compareTo(by);
        });
        final rows = <List<PdfWordBox>>[];
        for (final w in kept) {
          final wy = w.y + w.h * 0.5;
          var placed = false;
          for (var i = rows.length - 1; i >= 0 && i >= rows.length - 3; i--) {
            final r = rows[i];
            final ry = r.first.y + r.first.h * 0.5;
            if ((wy - ry).abs() <= math.max(w.h, r.first.h) * 0.55) {
              r.add(w);
              placed = true;
              break;
            }
          }
          if (!placed) rows.add(<PdfWordBox>[w]);
        }
        final orderedTokens = <String>[];
        for (final r in rows) {
          r.sort((a, b) => a.x.compareTo(b.x));
          for (final w in r) {
            orderedTokens.add(w.reconstructedToken);
          }
        }
        coordText =
            joinPdfTokens(orderedTokens).replaceAll(RegExp(r'-\s+'), '').trim();
      }
    }

    if (!forceOcr &&
        (coordText.runes.length >= 4 || !needsAutoOcrFallback(coordText))) {
      return PdfMarqueeExtractionResult(text: coordText, usedOcr: false);
    }
    if (pagePngBytes == null) {
      return PdfMarqueeExtractionResult(text: coordText, usedOcr: false);
    }
    final ocrText = await recognizeNormalizedRegion(
      pagePngBytes: pagePngBytes,
      normalizedRect: normalizedRect,
    );
    return PdfMarqueeExtractionResult(
      text: ocrText.isNotEmpty ? ocrText : coordText,
      usedOcr: ocrText.isNotEmpty,
    );
  }

  /// Groups boxed words into horizontal X-intervals (`gap > 0.022` = column gutter)
  /// and discards accidental neighbor-column edge slivers (`intervalWidth < primaryWidth * 0.40`).
  static List<PdfWordBox> _filterStrayGutterSlivers(List<PdfWordBox> hits) {
    final byX = List<PdfWordBox>.of(hits)..sort((a, b) => a.x.compareTo(b.x));
    final bands = <List<PdfWordBox>>[];
    var curBand = <PdfWordBox>[byX.first];
    var curMaxRight = byX.first.x + byX.first.w;

    for (var i = 1; i < byX.length; i++) {
      final w = byX[i];
      if (w.x - curMaxRight > 0.022) {
        bands.add(curBand);
        curBand = <PdfWordBox>[w];
        curMaxRight = w.x + w.w;
      } else {
        curBand.add(w);
        if (w.x + w.w > curMaxRight) curMaxRight = w.x + w.w;
      }
    }
    bands.add(curBand);
    if (bands.length <= 1) return hits;

    double bandWidth(List<PdfWordBox> b) {
      var minX = 1.0;
      var maxX = 0.0;
      for (final w in b) {
        if (w.x < minX) minX = w.x;
        if (w.x + w.w > maxX) maxX = w.x + w.w;
      }
      return math.max(0.005, maxX - minX);
    }

    var maxW = 0.0;
    for (final b in bands) {
      final bw = bandWidth(b);
      if (bw > maxW) maxW = bw;
    }
    if (maxW < 0.18) return hits;
    return <PdfWordBox>[
      for (final b in bands)
        if (bandWidth(b) >= maxW * 0.40) ...b,
    ];
  }

  static Future<String> recognizeNormalizedRegion({
    required Uint8List pagePngBytes,
    required ui.Rect normalizedRect,
  }) async {
    try {
      final codec = await ui.instantiateImageCodec(pagePngBytes);
      final frame = await codec.getNextFrame();
      final srcImg = frame.image;
      final imgW = srcImg.width.toDouble();
      final imgH = srcImg.height.toDouble();

      final left = (normalizedRect.left.clamp(0.0, 0.98) * imgW);
      final top = (normalizedRect.top.clamp(0.0, 0.98) * imgH);
      final right = (normalizedRect.right.clamp(0.02, 1.0) * imgW);
      final bottom = (normalizedRect.bottom.clamp(0.02, 1.0) * imgH);
      final cropW = (right - left).clamp(16.0, imgW);
      final cropH = (bottom - top).clamp(16.0, imgH);

      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      canvas.drawImageRect(
        srcImg,
        ui.Rect.fromLTWH(left, top, cropW, cropH),
        ui.Rect.fromLTWH(0, 0, cropW, cropH),
        ui.Paint(),
      );
      final picture = recorder.endRecording();
      final cropped = await picture.toImage(cropW.round(), cropH.round());
      final byteData =
          await cropped.toByteData(format: ui.ImageByteFormat.png);
      srcImg.dispose();
      cropped.dispose();
      if (byteData == null) return '';

      final tmpFile = File(
        p.join(
          Directory.systemTemp.path,
          'lingfer_pdf_box_${DateTime.now().microsecondsSinceEpoch}.png',
        ),
      );
      await tmpFile.writeAsBytes(byteData.buffer.asUint8List(), flush: true);
      try {
        final rawText = await _ocrChannel.invokeMethod<String>(
          'recognizeText',
          <String, dynamic>{'path': tmpFile.path},
        );
        return (rawText ?? '')
            .replaceAll(RegExp(r'-\s*\n\s*'), '')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
      } finally {
        if (tmpFile.existsSync()) {
          await tmpFile.delete();
        }
      }
    } catch (_) {
      return '';
    }
  }
}
