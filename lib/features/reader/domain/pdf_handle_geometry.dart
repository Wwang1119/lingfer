import 'dart:math' as math;
import 'dart:ui';

enum PdfMarqueeCorner { topLeft, topRight, bottomLeft, bottomRight }

/// Single source of truth for PDF teardrop handles and marquee corner handles (`V2.6 P0-2` & `P0-3`).
abstract final class PdfHandleGeometry {
  static const double knobRadius = 7.0;
  static const double hitRadius = 36.0;
  static const double stemGap = 5.5;
  static const double cornerKnobRadius = 5.5;
  static const double cornerHitRadius = 28.0;

  static Offset startKnob(Rect wordRectPx) =>
      Offset(wordRectPx.left, wordRectPx.top - stemGap);

  static Offset endKnob(Rect wordRectPx) =>
      Offset(wordRectPx.right, wordRectPx.bottom + stemGap);

  static List<Offset> marqueeCornersPx(Rect marqueeNorm, Size pageSize) {
    final box = Rect.fromLTRB(
      marqueeNorm.left * pageSize.width,
      marqueeNorm.top * pageSize.height,
      marqueeNorm.right * pageSize.width,
      marqueeNorm.bottom * pageSize.height,
    );
    return <Offset>[
      box.topLeft,
      box.topRight,
      box.bottomLeft,
      box.bottomRight,
    ];
  }

  static PdfMarqueeCorner? hitTestMarqueeCorner(
    Offset localPos,
    Rect marqueeNorm,
    Size pageSize,
  ) {
    final corners = marqueeCornersPx(marqueeNorm, pageSize);
    const values = PdfMarqueeCorner.values;
    PdfMarqueeCorner? best;
    var bestDist = cornerHitRadius;
    for (var i = 0; i < corners.length; i++) {
      final d = (localPos - corners[i]).distance;
      if (d <= bestDist) {
        bestDist = d;
        best = values[i];
      }
    }
    return best;
  }

  static Rect resizeMarqueeCorner({
    required Rect currentNorm,
    required PdfMarqueeCorner corner,
    required Offset pointerNorm,
  }) {
    final nx = pointerNorm.dx.clamp(0.0, 1.0);
    final ny = pointerNorm.dy.clamp(0.0, 1.0);
    double l = currentNorm.left;
    double t = currentNorm.top;
    double r = currentNorm.right;
    double b = currentNorm.bottom;
    switch (corner) {
      case PdfMarqueeCorner.topLeft:
        l = math.min(nx, r - 0.03);
        t = math.min(ny, b - 0.02);
      case PdfMarqueeCorner.topRight:
        r = math.max(nx, l + 0.03);
        t = math.min(ny, b - 0.02);
      case PdfMarqueeCorner.bottomLeft:
        l = math.min(nx, r - 0.03);
        b = math.max(ny, t + 0.02);
      case PdfMarqueeCorner.bottomRight:
        r = math.max(nx, l + 0.03);
        b = math.max(ny, t + 0.02);
    }
    return Rect.fromLTRB(l, t, r, b);
  }
}
