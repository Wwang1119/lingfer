import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart';
import 'package:flutter/physics.dart';

import '../../importer/domain/pdf_page_layout.dart';

/// Bidirectional UI bridge connecting Original PDF continuous zoom with the
/// reader `Aa` panel (`R1`: PDF page zoom stays independent of shared font size).
class PdfViewZoomBridge extends ChangeNotifier {
  PdfViewZoomBridge({double initialScale = 1.0})
      : _scale = initialScale.clamp(1.0, 3.5);

  double _scale;
  ValueChanged<double>? _onSetScaleRequested;

  double get scale => _scale;
  bool get canZoomOut => _scale > 1.01;
  bool get canZoomIn => _scale < 3.49;

  void bind({
    required double currentScale,
    required ValueChanged<double> onRequestScale,
  }) {
    _scale = currentScale.clamp(1.0, 3.5);
    _onSetScaleRequested = onRequestScale;
  }

  void unbind(ValueChanged<double> handler) {
    if (_onSetScaleRequested == handler) {
      _onSetScaleRequested = null;
    }
  }

  void reportLiveScale(double nextScale) {
    final clamped = nextScale.clamp(1.0, 3.5);
    if ((clamped - _scale).abs() < 0.005) return;
    _scale = clamped;
    notifyListeners();
  }

  void setScale(double targetScale) {
    final clamped = targetScale.clamp(1.0, 3.5);
    _scale = clamped;
    _onSetScaleRequested?.call(clamped);
    notifyListeners();
  }

  void stepScale(double delta) => setScale(_scale + delta);

  void resetScale() => setScale(1.0);
}

/// Pure geometry & focal-point anchoring state for continuous document-wide PDF zoom (`V2.7.0`).
class PdfContinuousZoomController {
  static const double topPad = 8.0;
  static const double bottomPad = 56.0;
  static const double pageGap = 6.0;

  List<double> baseHeights = const <double>[];
  List<double> baseCumH = const <double>[0.0];
  double viewportWidth = 0;
  double viewportHeight = 0;
  double basePageWidth = 0;

  double scale = 1.0;
  double panX = 0.0;
  double pinchBaseScale = 1.0;

  bool ensureBaseGeometry({
    required double viewW,
    required double viewH,
    required List<PdfPageDimension> dims,
  }) {
    viewportHeight = viewH;
    if (viewW <= 0 || dims.isEmpty) return false;
    final baseW = math.min(760.0, math.max(120.0, viewW - 16.0));
    if ((viewW - viewportWidth).abs() < 0.5 &&
        (baseW - basePageWidth).abs() < 0.5 &&
        baseHeights.length == dims.length) {
      return false;
    }
    viewportWidth = viewW;
    basePageWidth = baseW;
    final heights = List<double>.filled(dims.length, 0);
    final cum = List<double>.filled(dims.length + 1, 0);
    for (var i = 0; i < dims.length; i++) {
      heights[i] = baseW / dims[i].aspectRatio;
      cum[i + 1] = cum[i] + heights[i];
    }
    baseHeights = heights;
    baseCumH = cum;
    panX = clampPanX(panX, scale);
    return true;
  }

  double pageTopOffset(int i, [double? atScale]) =>
      topPad + (atScale ?? scale) * baseCumH[i] + i * pageGap;

  double? itemExtent(int i, [double? atScale]) {
    if (i < 0 || i >= baseHeights.length) return null;
    final gap = i + 1 < baseHeights.length ? pageGap : 0.0;
    return baseHeights[i] * (atScale ?? scale) + gap;
  }

  double visibleTopInPage(int i, double scrollOffset) {
    if (i < 0 || i >= baseHeights.length) return 0.0;
    return math.max(0.0, scrollOffset - pageTopOffset(i));
  }

  double computedMaxScroll([double? atScale]) {
    if (baseHeights.isEmpty) return 0.0;
    final s = atScale ?? scale;
    final totalH = topPad +
        s * baseCumH.last +
        math.max(0, baseHeights.length - 1) * pageGap +
        bottomPad;
    return math.max(0.0, totalH - viewportHeight);
  }

  double get effectivePanX => effectivePanXAt(scale);

  double effectivePanXAt(double atScale) {
    final scaledW = basePageWidth * atScale;
    if (scaledW <= viewportWidth) return (viewportWidth - scaledW) * 0.5;
    return panX.clamp(viewportWidth - scaledW, 0.0);
  }

  double clampPanX(double rawPanX, [double? atScale]) {
    final scaledW = basePageWidth * (atScale ?? scale);
    if (scaledW <= viewportWidth) return 0.0;
    return rawPanX.clamp(viewportWidth - scaledW, 0.0);
  }

  bool get canPanHorizontally => basePageWidth * scale > viewportWidth + 0.5;

  int binarySearchPage(double offset, [double? atScale]) {
    if (baseHeights.isEmpty) return 0;
    final s = atScale ?? scale;
    var lo = 0;
    var hi = baseHeights.length - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) >> 1;
      if (pageTopOffset(mid, s) <= offset) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return lo;
  }

  /// Applies 2-finger pinch scale while keeping the exact word under [focal] anchored
  /// both horizontally (`panX`) and vertically (`returned nextScrollOffset`).
  double applyPinchUpdate({
    required double gestureScale,
    required Offset focal,
    required Offset focalDelta,
    required double currentScrollOffset,
  }) {
    final s0 = scale;
    final s1 = (pinchBaseScale * gestureScale).clamp(1.0, 3.5);
    final oldEffX = effectivePanXAt(s0);
    final docX =
        ((focal.dx - focalDelta.dx - oldEffX) / s0).clamp(0.0, basePageWidth);
    final nextPanX = clampPanX(focal.dx - docX * s1, s1);

    final absY0 = math.max(0.0, currentScrollOffset + focal.dy - focalDelta.dy);
    final pIdx = binarySearchPage(absY0, s0);
    final localUnscaledY =
        ((absY0 - pageTopOffset(pIdx, s0)) / s0).clamp(0.0, baseHeights[pIdx]);
    final absY1 = pageTopOffset(pIdx, s1) + localUnscaledY * s1;
    final nextScroll = (absY1 - focal.dy).clamp(0.0, computedMaxScroll(s1));

    scale = s1;
    panX = nextPanX;
    return nextScroll;
  }

  /// Toggles document-wide 1.0x <-> 2.0x zoom centered horizontally on [localInScaledPage.dx]
  /// and vertically anchored on [pageIdx] at [localInScaledPage.dy].
  double applyDoubleTap({
    required int pageIdx,
    required Offset localInScaledPage,
    required double currentScrollOffset,
  }) {
    final s0 = scale;
    final s1 = s0 > 1.05 ? 1.0 : 2.0;
    final unscaledX = (localInScaledPage.dx / s0).clamp(0.0, basePageWidth);
    final unscaledY =
        (localInScaledPage.dy / s0).clamp(0.0, baseHeights[pageIdx]);
    final viewportFocalY =
        (pageTopOffset(pageIdx, s0) + localInScaledPage.dy) -
            currentScrollOffset;

    panX = s1 <= 1.01 ? 0.0 : clampPanX(viewportWidth * 0.5 - unscaledX * s1, s1);
    scale = s1;
    return (pageTopOffset(pageIdx, s1) + unscaledY * s1 - viewportFocalY)
        .clamp(0.0, computedMaxScroll(s1));
  }

  /// Applies an explicit zoom level (e.g. from the `Aa` panel) anchored at the viewport center (`R1`).
  double applyExplicitScale({
    required double targetScale,
    required double currentScrollOffset,
  }) {
    final s0 = scale;
    final s1 = targetScale.clamp(1.0, 3.5);
    if (baseHeights.isEmpty) {
      scale = s1;
      if (s1 <= 1.01) panX = 0.0;
      return currentScrollOffset;
    }
    final focal = Offset(viewportWidth * 0.5, viewportHeight * 0.35);
    final oldEffX = effectivePanXAt(s0);
    final docX = ((focal.dx - oldEffX) / s0).clamp(0.0, basePageWidth);
    final nextPanX = s1 <= 1.01 ? 0.0 : clampPanX(focal.dx - docX * s1, s1);

    final absY0 = math.max(0.0, currentScrollOffset + focal.dy);
    final pIdx = binarySearchPage(absY0, s0);
    final localUnscaledY =
        ((absY0 - pageTopOffset(pIdx, s0)) / s0).clamp(0.0, baseHeights[pIdx]);
    final absY1 = pageTopOffset(pIdx, s1) + localUnscaledY * s1;
    final nextScroll = (absY1 - focal.dy).clamp(0.0, computedMaxScroll(s1));

    scale = s1;
    panX = nextPanX;
    return nextScroll;
  }

  /// Snapshot vertical anchor fraction `[0..1]` within [pageIdx] before a
  /// viewport resize / Portrait <-> Landscape rotation (`P3`).
  double capturePageAnchorFraction(int pageIdx, double currentOffset) {
    if (pageIdx < 0 || pageIdx >= baseHeights.length) return 0.0;
    final h = math.max(1.0, baseHeights[pageIdx] * scale);
    return ((currentOffset - pageTopOffset(pageIdx)) / h).clamp(0.0, 1.0);
  }

  /// Computes the re-anchored scroll offset after [ensureBaseGeometry] updates
  /// [baseHeights] for a rotated or resized viewport (`P3`).
  double reanchoredOffsetForPage(int pageIdx, double anchorFraction) {
    if (pageIdx < 0 || pageIdx >= baseHeights.length) return 0.0;
    final raw =
        pageTopOffset(pageIdx) + anchorFraction * baseHeights[pageIdx] * scale;
    return raw.clamp(0.0, computedMaxScroll());
  }

  ({double target, Duration duration})? computeFling({
    required double currentOffset,
    required double velocityY,
  }) {
    if (velocityY.abs() < 180.0 || baseHeights.isEmpty) return null;
    final sim = FrictionSimulation(0.06, currentOffset, -velocityY);
    final target = sim.finalX.clamp(0.0, computedMaxScroll());
    final dist = (target - currentOffset).abs();
    if (dist < 4.0) return null;
    return (
      target: target,
      duration: Duration(milliseconds: (dist * 0.55).round().clamp(140, 420)),
    );
  }
}
