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

  /// Evaluates marquee box automatically:
  /// 1. Multi-line selections (`>= 2` full lines with `>= 60%` width coverage) snap to full lines,
  ///    discarding accidental neighbor-column edges (`< 60%`).
  /// 2. Single-line or phrase selections (`< 2` full lines) directly extract the boxed PDF words.
  /// 3. Image/formula/scanned regions (`< 2` alphabetic words in PDF text layer) automatically run offline PNG crop OCR.
  static Future<PdfMarqueeExtractionResult> evaluateBoxSelection({
    required ui.Rect normalizedRect,
    required PdfPageLayoutData? layout,
    required Uint8List? pagePngBytes,
    bool forceOcr = false,
  }) async {
    var coordText = '';
    if (!forceOcr && layout != null && layout.words.isNotEmpty) {
      final fullLines = <String, List<PdfWordBox>>{};
      final hitWordsByLine = <String, List<PdfWordBox>>{};
      final lineOrder = <String>[];
      final rawHitTokens = <String>[];

      for (final w in layout.words) {
        if (w.isPageFurniture) continue;
        final key = '${w.columnIndex}:${w.lineIndex}';
        if (!fullLines.containsKey(key)) {
          fullLines[key] = <PdfWordBox>[];
          lineOrder.add(key);
        }
        fullLines[key]!.add(w);
        final cx = w.x + w.w * 0.5;
        final cy = w.y + w.h * 0.5;
        if (normalizedRect.contains(ui.Offset(cx, cy))) {
          hitWordsByLine.putIfAbsent(key, () => <PdfWordBox>[]).add(w);
          rawHitTokens.add(w.reconstructedToken);
        }
      }

      final snappedTokens = <String>[];
      var keptLinesCount = 0;
      for (final key in lineOrder) {
        final hits = hitWordsByLine[key];
        if (hits == null || hits.isEmpty) continue;
        final full = fullLines[key]!;
        final fullMinX = full.first.x;
        final fullMaxX = full.last.x + full.last.w;
        final fullW = math.max(0.01, fullMaxX - fullMinX);
        final hitMinX = hits.first.x;
        final hitMaxX = hits.last.x + hits.last.w;
        final coveredRatio = (hitMaxX - hitMinX + hits.first.w * 0.4) / fullW;
        if (coveredRatio >= 0.60) {
          keptLinesCount += 1;
          for (final w in full) {
            snappedTokens.add(w.reconstructedToken);
          }
        }
      }

      final chosenTokens = keptLinesCount >= 2 ? snappedTokens : rawHitTokens;
      coordText = chosenTokens.join(' ').replaceAll(RegExp(r'-\s+'), '').trim();
    }

    if (!forceOcr &&
        (coordText.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).length >=
                2 ||
            !needsAutoOcrFallback(coordText))) {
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
