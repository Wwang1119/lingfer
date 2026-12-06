import 'dart:typed_data';

import 'package:flutter/cupertino.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../importer/domain/pdf_page_layout.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../domain/pdf_page_gloss_controller.dart';

/// Single rendered PDF page surface with interactive word hit-testing and
/// clearance-safe overlay annotations (`Phase F`).
class PdfInteractivePageSurface extends StatelessWidget {
  const PdfInteractivePageSurface({
    required this.pageIndex,
    required this.totalPages,
    required this.dimension,
    required this.pngBytes,
    required this.layout,
    required this.overlays,
    required this.selectedWordIndex,
    required this.onTapLocal,
    super.key,
  });

  final int pageIndex;
  final int totalPages;
  final PdfPageDimension dimension;
  final Uint8List? pngBytes;
  final PdfPageLayoutData? layout;
  final List<PdfWordOverlayItem> overlays;
  final int? selectedWordIndex;
  final void Function(Offset localPos, Size renderedSize) onTapLocal;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        AspectRatio(
          aspectRatio: dimension.aspectRatio,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final pageSize =
                  Size(constraints.maxWidth, constraints.maxHeight);
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) => onTapLocal(d.localPosition, pageSize),
                child: DecoratedBox(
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
                            foregroundPainter: _PdfWordOverlayPainter(
                              layout: layout,
                              overlays: overlays,
                              selectedWordIndex: selectedWordIndex,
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
                ),
              );
            },
          ),
        ),
        const SizedBox(height: LingferTokens.space4),
        Text(
          '${pageIndex + 1} / $totalPages',
          style: TextStyle(
            color: palette.inkSecondary,
            fontSize: LingferTokens.fontSizeGloss,
          ),
        ),
      ],
    );
  }
}

class _PdfWordOverlayPainter extends CustomPainter {
  const _PdfWordOverlayPainter({
    required this.layout,
    required this.overlays,
    required this.selectedWordIndex,
    required this.glossColor,
    required this.revisitColor,
  });

  final PdfPageLayoutData? layout;
  final List<PdfWordOverlayItem> overlays;
  final int? selectedWordIndex;
  final Color glossColor;
  final Color revisitColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (layout != null &&
        selectedWordIndex != null &&
        selectedWordIndex! >= 0 &&
        selectedWordIndex! < layout!.words.length) {
      final selRect =
          layout!.words[selectedWordIndex!].toPixelRect(size).inflate(2.0);
      canvas.drawRRect(
        RRect.fromRectAndRadius(selRect, const Radius.circular(3)),
        Paint()..color = LingferTokens.pdfWordSelectedFill,
      );
    }

    final tintPaint = Paint()..color = LingferTokens.pdfWordTintLight;
    final anchorPaint = Paint()
      ..color = glossColor.withValues(alpha: 0.55)
      ..strokeWidth = 1.1;
    final revisitPaint = Paint()
      ..color = revisitColor
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;

    final paintedGlossBounds = <Rect>[];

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

      // Float micro-gloss ONLY when inter-line clearance guarantees zero overlap
      final clearancePx = item.box.clearanceAbove * size.height;
      if (item.shortZh.isEmpty || clearancePx < 10.2) continue;

      final microFontSize = (rect.height * 0.62).clamp(8.0, 10.5);
      final tp = TextPainter(
        text: TextSpan(
          text: item.shortZh,
          style: TextStyle(
            fontFamily: LingferTokens.glossFontFamily,
            color: glossColor,
            fontSize: microFontSize,
            fontWeight: FontWeight.w600,
            height: 1.0,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();

      if (tp.height > clearancePx + 1.2) continue;
      final gx = (rect.center.dx - tp.width * 0.5)
          .clamp(2.0, (size.width - tp.width - 2.0).clamp(2.0, size.width));
      final gy = rect.top - tp.height - 0.5;
      if (gy < 1.0) continue;

      final candidate = Rect.fromLTWH(gx - 2, gy, tp.width + 4, tp.height);
      if (paintedGlossBounds.any((prev) => prev.overlaps(candidate))) {
        continue;
      }
      paintedGlossBounds.add(candidate);
      tp.paint(canvas, Offset(gx, gy));
    }
  }

  @override
  bool shouldRepaint(covariant _PdfWordOverlayPainter oldDelegate) {
    return oldDelegate.overlays != overlays ||
        oldDelegate.selectedWordIndex != selectedWordIndex ||
        oldDelegate.layout != layout ||
        oldDelegate.glossColor != glossColor;
  }
}
