import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../../importer/domain/pdf_page_layout.dart';

class PdfMarqueeExtractionResult {
  const PdfMarqueeExtractionResult({
    required this.text,
    required this.usedOcr,
  });

  final String text;
  final bool usedOcr;
}

/// Crops a normalized `[0..1]` region out of a rendered PDF page PNG and runs
/// offline on-device OCR via `lingfer/vision_ocr` (`Stage G2`, Section 5.2).
abstract final class PdfCropOcrHelper {
  static const MethodChannel _ocrChannel = MethodChannel('lingfer/vision_ocr');

  static bool needsAutoOcrFallback(String extractedBoxText) {
    final trimmed = extractedBoxText.trim();
    if (trimmed.isEmpty) return true;
    final alphaWords = RegExp(r'[A-Za-z]{2,}').allMatches(trimmed).length;
    return alphaWords < 3;
  }

  static double computeCapsuleTopOffset({
    required ui.Size pageSize,
    required PdfPageLayoutData? layout,
    required int? rangeStart,
    required ui.Rect? marqueeNorm,
  }) {
    double anchorY = 0.25;
    if (marqueeNorm != null) {
      anchorY = marqueeNorm.top;
    } else if (layout != null && rangeStart != null) {
      anchorY = layout.words[rangeStart].y;
    }
    final rawTop = anchorY * pageSize.height - 54;
    return rawTop < 8
        ? ((anchorY * pageSize.height) + 28).clamp(8.0, pageSize.height - 90)
        : rawTop;
  }

  /// Snaps pointer position to the nearest word strictly inside `lockedColumn` (`Section 5.2`).
  static int? nearestWordInColumn({
    required ui.Offset localPos,
    required ui.Size pageSize,
    required PdfPageLayoutData layout,
    required int lockedColumn,
  }) {
    final nx = (localPos.dx / pageSize.width).clamp(0.0, 1.0);
    final ny = (localPos.dy / pageSize.height).clamp(0.0, 1.0);
    int? best;
    var bestScore = double.infinity;
    for (var i = 0; i < layout.words.length; i++) {
      final w = layout.words[i];
      if (w.columnIndex != lockedColumn) continue;
      final dy = (ny - (w.y + w.h * 0.5)).abs() * 3.0;
      final dx = (nx - (w.x + w.w * 0.5)).abs();
      final score = dy + dx;
      if (score < bestScore) {
        bestScore = score;
        best = i;
      }
    }
    return best;
  }

  static Future<PdfMarqueeExtractionResult> evaluateBoxSelection({
    required ui.Rect normalizedRect,
    required PdfPageLayoutData? layout,
    required Uint8List? pagePngBytes,
    required bool forceOcr,
  }) async {
    final picked = <String>[];
    if (!forceOcr && layout != null) {
      for (final w in layout.words) {
        final cx = w.x + w.w * 0.5;
        final cy = w.y + w.h * 0.5;
        if (normalizedRect.contains(ui.Offset(cx, cy))) {
          picked.add(w.surface);
        }
      }
    }
    final coordText = picked.join(' ');
    if (!forceOcr && !needsAutoOcrFallback(coordText)) {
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
      final cropped =
          await picture.toImage(cropW.round(), cropH.round());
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
