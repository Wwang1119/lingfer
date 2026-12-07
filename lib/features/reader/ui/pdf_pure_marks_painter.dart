import 'dart:typed_data';

import 'package:flutter/cupertino.dart';

import '../../../app/theme/tokens.dart';
import '../../importer/domain/pdf_page_layout.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../domain/pdf_handle_geometry.dart';
import '../domain/pdf_page_gloss_controller.dart';

/// Paper card container + `PdfPureMarksPainter` overlay (`Stage G2`, Section 4.2).
class PdfPagePaperCanvas extends StatelessWidget {
  const PdfPagePaperCanvas({
    required this.pngBytes,
    required this.layout,
    required this.overlays,
    required this.selectedWordIndex,
    required this.rangeStart,
    required this.rangeEnd,
    required this.marqueeNorm,
    required this.palette,
    super.key,
  });

  final Uint8List? pngBytes;
  final PdfPageLayoutData? layout;
  final List<PdfWordOverlayItem> overlays;
  final int? selectedWordIndex;
  final int? rangeStart;
  final int? rangeEnd;
  final Rect? marqueeNorm;
  final LingferPalette palette;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: LingferTokens.pdfPaperCanvas,
        borderRadius: BorderRadius.circular(LingferTokens.space8),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: LingferTokens.lightCardShadowAmbient,
            blurRadius: 20,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(LingferTokens.space8),
        child: pngBytes == null
            ? const Center(child: CupertinoActivityIndicator())
            : CustomPaint(
                foregroundPainter: PdfPureMarksPainter(
                  layout: layout,
                  overlays: overlays,
                  selectedWordIndex: selectedWordIndex,
                  rangeStart: rangeStart,
                  rangeEnd: rangeEnd,
                  marqueeNorm: marqueeNorm,
                  brandColor: palette.brand,
                  glossColor: palette.gloss,
                  revisitColor: palette.revisit,
                ),
                child: Image.memory(
                  pngBytes!,
                  fit: BoxFit.fill,
                  gaplessPlayback: true,
                ),
              ),
      ),
    );
  }
}

/// Paints stable word marks, revisit amber dots, selection highlights,
/// dual teardrop handles, and marquee selection box on native PDF pages (`Stage G2`, Section 4.2).
/// Strictly NEVER paints inline Chinese text on bitmap PDF pages (`Law 1` & `Law 2`).
class PdfPureMarksPainter extends CustomPainter {
  const PdfPureMarksPainter({
    required this.layout,
    required this.overlays,
    required this.selectedWordIndex,
    required this.rangeStart,
    required this.rangeEnd,
    required this.marqueeNorm,
    required this.brandColor,
    required this.glossColor,
    required this.revisitColor,
  });

  final PdfPageLayoutData? layout;
  final List<PdfWordOverlayItem> overlays;
  final int? selectedWordIndex;
  final int? rangeStart;
  final int? rangeEnd;
  final Rect? marqueeNorm;
  final Color brandColor;
  final Color glossColor;
  final Color revisitColor;

  @override
  void paint(Canvas canvas, Size size) {
    final selectionFill = Paint()..color = LingferTokens.pdfWordSelectedFill;

    // 1. Paint single-word tap highlight
    if (layout != null &&
        selectedWordIndex != null &&
        selectedWordIndex! >= 0 &&
        selectedWordIndex! < layout!.words.length) {
      final selRect =
          layout!.words[selectedWordIndex!].toPixelRect(size).inflate(2.0);
      canvas.drawRRect(
        RRect.fromRectAndRadius(selRect, const Radius.circular(3)),
        selectionFill,
      );
    }

    // 2. Paint word-range highlight + dual teardrop handles
    if (layout != null &&
        rangeStart != null &&
        rangeEnd != null &&
        layout!.words.isNotEmpty) {
      final s = rangeStart!.clamp(0, layout!.words.length - 1);
      final e = rangeEnd!.clamp(s, layout!.words.length - 1);
      for (var i = s; i <= e; i++) {
        final r = layout!.words[i].toPixelRect(size).inflate(1.2);
        canvas.drawRRect(
          RRect.fromRectAndRadius(r, const Radius.circular(2)),
          selectionFill,
        );
      }
      final firstRect = layout!.words[s].toPixelRect(size);
      final lastRect = layout!.words[e].toPixelRect(size);
      _paintTeardropHandle(canvas, wordRectPx: firstRect, isStart: true);
      _paintTeardropHandle(canvas, wordRectPx: lastRect, isStart: false);
    }

    // 3. Paint marquee box selection + 4 corner handles if active (`P0-3`)
    if (marqueeNorm != null) {
      final box = Rect.fromLTRB(
        marqueeNorm!.left * size.width,
        marqueeNorm!.top * size.height,
        marqueeNorm!.right * size.width,
        marqueeNorm!.bottom * size.height,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(box, const Radius.circular(6)),
        selectionFill,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(box, const Radius.circular(6)),
        Paint()
          ..color = brandColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
      final knobPaint = Paint()..color = brandColor;
      for (final corner in PdfHandleGeometry.marqueeCornersPx(marqueeNorm!, size)) {
        canvas.drawCircle(corner, PdfHandleGeometry.cornerKnobRadius, knobPaint);
      }
    }

    // 4. Paint stable word marks (soft tint + thin underline + revisit dotted line)
    final tintPaint = Paint()..color = LingferTokens.pdfWordTintLight;
    final anchorPaint = Paint()
      ..color = glossColor.withValues(alpha: 0.55)
      ..strokeWidth = 1.1;
    final revisitPaint = Paint()
      ..color = revisitColor
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;

    for (final item in overlays) {
      final rect = item.box.toPixelRect(size);
      if (item.kind == GlossKind.revisit) {
        final y = rect.bottom + 0.8;
        var x = rect.left;
        while (x < rect.right) {
          final endX = (x + 2.5).clamp(x, rect.right);
          canvas.drawLine(Offset(x, y), Offset(endX, y), revisitPaint);
          x += 4.8;
        }
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect.inflate(0.8), const Radius.circular(2.2)),
          tintPaint,
        );
        canvas.drawLine(
          Offset(rect.left, rect.bottom + 0.5),
          Offset(rect.right, rect.bottom + 0.5),
          anchorPaint,
        );
      }
    }
  }

  void _paintTeardropHandle(
    Canvas canvas, {
    required Rect wordRectPx,
    required bool isStart,
  }) {
    final stemPaint = Paint()
      ..color = brandColor
      ..strokeWidth = 2.2;
    final x = isStart ? wordRectPx.left : wordRectPx.right;
    canvas.drawLine(
      Offset(x, wordRectPx.top),
      Offset(x, wordRectPx.bottom),
      stemPaint,
    );
    final knobCenter = isStart
        ? PdfHandleGeometry.startKnob(wordRectPx)
        : PdfHandleGeometry.endKnob(wordRectPx);
    canvas.drawCircle(
      knobCenter,
      PdfHandleGeometry.knobRadius,
      Paint()..color = brandColor,
    );
  }

  @override
  bool shouldRepaint(covariant PdfPureMarksPainter oldDelegate) {
    return oldDelegate.overlays != overlays ||
        oldDelegate.selectedWordIndex != selectedWordIndex ||
        oldDelegate.rangeStart != rangeStart ||
        oldDelegate.rangeEnd != rangeEnd ||
        oldDelegate.marqueeNorm != marqueeNorm ||
        oldDelegate.layout != layout ||
        oldDelegate.glossColor != glossColor;
  }
}
