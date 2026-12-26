import 'dart:math' as math;

/// Input word span prior to XY-Cut ordering and character indexing (`Stage G0` / `V2.6 P0-5`).
class RawPdfWord {
  const RawPdfWord({
    required this.surface,
    required this.x,
    required this.y,
    required this.w,
    required this.h,
    this.clearanceAbove = 0,
    this.trailingPunct = '',
    this.leadingPunct = '',
    this.suspectMerged = false,
  });

  final String surface, trailingPunct, leadingPunct;
  final double x, y, w, h, clearanceAbove;
  final bool suspectMerged;

  double get centerY => y + h * .5;

  /// Ignore a malformed native entry without losing valid words on its page.
  static RawPdfWord? fromChannel(Object? raw) {
    if (raw is! Map || raw['surface'] is! String) return null;
    double number(String name) {
      final value = raw[name];
      return value is num ? value.toDouble() : double.nan;
    }

    String punctuation(String name) {
      final value = raw[name];
      return value is String ? value : '';
    }

    return RawPdfWord(
      surface: (raw['surface'] as String).trim(),
      x: number('x'),
      y: number('y'),
      w: number('w'),
      h: number('h'),
      clearanceAbove: number('clearanceAbove'),
      leadingPunct: punctuation('leadingPunct'),
      trailingPunct: punctuation('trailingPunct'),
      suspectMerged: raw['suspectMerged'] == true,
    );
  }

  RawPdfWord? _clipped() {
    if (surface.trim().isEmpty ||
        !x.isFinite ||
        !y.isFinite ||
        !w.isFinite ||
        !h.isFinite ||
        w <= 0 ||
        h <= 0) {
      return null;
    }
    final left = math.max(0.0, x), top = math.max(0.0, y);
    final right = math.min(1.0, x + w), bottom = math.min(1.0, y + h);
    if (right <= left || bottom <= top) return null;
    final clearance = clearanceAbove.isFinite
        ? clearanceAbove.clamp(0.0, top)
        : 0.0;
    if (left == x &&
        top == y &&
        x + w <= 1 &&
        y + h <= 1 &&
        clearance == clearanceAbove) {
      return this;
    }
    return RawPdfWord(
      surface: surface,
      x: left,
      y: top,
      w: right - left,
      h: bottom - top,
      clearanceAbove: clearance,
      leadingPunct: leadingPunct,
      trailingPunct: trailingPunct,
      suspectMerged: suspectMerged,
    );
  }

  static int readingOrder(RawPdfWord a, RawPdfWord b) {
    // Row membership is fuzzy. Sorting must still be transitive when A
    // overlaps B and B overlaps C but A and C are on different baselines.
    final vertical = a.centerY.compareTo(b.centerY);
    return vertical != 0 ? vertical : acrossLine(a, b);
  }

  static int acrossLine(RawPdfWord a, RawPdfWord b) {
    var cmp = a.x.compareTo(b.x);
    if (cmp == 0) cmp = a.y.compareTo(b.y);
    if (cmp == 0) cmp = a.w.compareTo(b.w);
    if (cmp == 0) cmp = a.h.compareTo(b.h);
    if (cmp == 0) cmp = a.surface.compareTo(b.surface);
    if (cmp == 0) cmp = a.leadingPunct.compareTo(b.leadingPunct);
    if (cmp == 0) cmp = a.trailingPunct.compareTo(b.trailingPunct);
    if (cmp == 0) cmp = a.clearanceAbove.compareTo(b.clearanceAbove);
    if (cmp == 0 && a.suspectMerged != b.suspectMerged) {
      return a.suspectMerged ? 1 : -1;
    }
    return cmp;
  }
}

/// Filters oversized background/diagonal watermark boxes that spatially overlap
/// normal body words, while preserving non-overlapping titles and drop caps.
List<RawPdfWord> visiblePdfWords(List<RawPdfWord> boxes) {
  final raw = <RawPdfWord>[for (final box in boxes) ?box._clipped()];
  if (raw.length < 6) return raw;
  final heights = raw.map((w) => w.h).toList()..sort();
  final medianH = heights[heights.length ~/ 2];
  final normalWords = raw
      .where((w) => w.h <= medianH * 1.75)
      .toList(growable: false);
  if (normalWords.length < 4 || heights.last <= medianH * 2.1) return raw;
  // A normal box starts at most 1.75 median heights before its bottom.
  normalWords.sort((a, b) => a.y.compareTo(b.y));

  bool overlapsBody(RawPdfWord wm) {
    final ix = wm.w * 0.10;
    final iy = wm.h * 0.10;
    final wx0 = wm.x + ix;
    final wy0 = wm.y + iy;
    final wx1 = wm.x + wm.w - ix;
    final wy1 = wm.y + wm.h - iy;
    if (wx1 <= wx0 || wy1 <= wy0) return false;
    var first = 0;
    var after = normalWords.length;
    while (first < after) {
      final mid = (first + after) ~/ 2;
      if (normalWords[mid].y + medianH * 1.75 <= wy0) {
        first = mid + 1;
      } else {
        after = mid;
      }
    }
    for (var i = first; i < normalWords.length; i++) {
      final o = normalWords[i];
      if (o.y >= wy1) break;
      final ox = math.min(wx1, o.x + o.w) - math.max(wx0, o.x);
      final oy = math.min(wy1, o.y + o.h) - math.max(wy0, o.y);
      if (ox > 0 &&
          oy > 0 &&
          (ox * oy) >= math.max(0.00001, o.w * o.h) * 0.28) {
        return true;
      }
    }
    return false;
  }

  final kept = <RawPdfWord>[
    for (final w in raw)
      if (!(w.h > medianH * 2.1 && overlapsBody(w))) w,
  ];
  return kept.isEmpty ? raw : kept;
}
