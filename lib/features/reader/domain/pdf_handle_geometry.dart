import 'dart:ui';

/// Single source of truth for PDF selection teardrop handle geometry (`V2.6 P0-2` / `R3`).
/// Both `PdfPureMarksPainter` and `PdfInteractivePageSurface` hit-testing MUST call this.
abstract final class PdfHandleGeometry {
  static const double knobRadius = 7.0;
  static const double hitRadius = 36.0;
  static const double stemGap = 5.5;

  static Offset startKnob(Rect wordRectPx) =>
      Offset(wordRectPx.left, wordRectPx.top - stemGap);

  static Offset endKnob(Rect wordRectPx) =>
      Offset(wordRectPx.right, wordRectPx.bottom + stemGap);
}
