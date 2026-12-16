import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../lexicon/domain/lexicon_models.dart';
import '../domain/gloss_layout_resolver.dart';

/// Debug-only (`kDebugMode`) toggle overlaying English baselines, actual glyph
/// bounds, Chinese gloss boxes, and word touch hit-boxes (`R2`).
final ValueNotifier<bool> debugGlossMetricsOverlayNotifier =
    ValueNotifier<bool>(false);

const TextHeightBehavior kUnifiedParagraphHeightBehavior = TextHeightBehavior(
  applyHeightToFirstAscent: false,
  applyHeightToLastDescent: false,
  leadingDistribution: TextLeadingDistribution.even,
);

TextPainter buildGlossedBodyTextPainter({
  required String text,
  required TextStyle style,
  required TextScaler textScaler,
  required Locale? locale,
  required TextHeightBehavior heightBehavior,
  required double maxWidth,
}) {
  return TextPainter(
    text: TextSpan(text: text, style: style),
    textAlign: TextAlign.left,
    textDirection: TextDirection.ltr,
    textScaler: textScaler,
    locale: locale,
    textWidthBasis: TextWidthBasis.parent,
    textHeightBehavior: heightBehavior,
  )..layout(maxWidth: maxWidth);
}

class GlossWordSegmentMark {
  const GlossWordSegmentMark({
    required this.gloss,
    required this.lineIndex,
    required this.wordLeft,
    required this.wordRight,
    required this.baseline,
    required this.englishInkTop,
    required this.englishInkBottom,
    required this.underlineY,
  });

  final WordGloss gloss;
  final int lineIndex;
  final double wordLeft;
  final double wordRight;
  final double baseline;
  final double englishInkTop;
  final double englishInkBottom;
  final double underlineY;

  GlossWordSegmentMark shiftedBy(double dy) => GlossWordSegmentMark(
        gloss: gloss,
        lineIndex: lineIndex,
        wordLeft: wordLeft,
        wordRight: wordRight,
        baseline: baseline + dy,
        englishInkTop: englishInkTop + dy,
        englishInkBottom: englishInkBottom + dy,
        underlineY: underlineY + dy,
      );
}

class PlacedChineseLabel {
  const PlacedChineseLabel({
    required this.box,
    required this.visibleZhInkRect,
    required this.tapHitRect,
  });

  final PlacedGlossBox box;
  final Rect visibleZhInkRect;
  final Rect tapHitRect;

  /// Visible vertical pixel gap between Chinese bottom strokes and English top strokes.
  double get visibleInkGap => box.englishInkTop - visibleZhInkRect.bottom;
}

/// Complete single-source-of-truth layout measurement shared by
/// `GlossedParagraphText`, `GlossForegroundPainter`, hit-testing, and tests (`R2`).
class GlossParagraphLayoutPlan {
  const GlossParagraphLayoutPlan({
    required this.maxWidth,
    required this.firstLineTopPad,
    required this.bodyHeight,
    required this.lineBaselines,
    required this.segmentMarks,
    required this.placedLabels,
  });

  final double maxWidth;
  final double firstLineTopPad;
  final double bodyHeight;
  final List<double> lineBaselines;
  final List<GlossWordSegmentMark> segmentMarks;
  final List<PlacedChineseLabel> placedLabels;

  double get totalCanvasHeight => firstLineTopPad + bodyHeight;
}

/// Computes unified English glyph metrics, dynamic first-line headroom, and
/// collision-free Chinese ruby placements (`R2`).
GlossParagraphLayoutPlan computeGlossParagraphLayout({
  required String text,
  required TextStyle effectiveBodyStyle,
  required TextStyle glossStyle,
  required TextScaler textScaler,
  required Locale? locale,
  required TextHeightBehavior heightBehavior,
  required double maxWidth,
  required List<WordGloss> glosses,
  required bool showInlineZh,
}) {
  if (maxWidth <= 0 || text.isEmpty) {
    return GlossParagraphLayoutPlan(
      maxWidth: math.max(0, maxWidth), firstLineTopPad: 0, bodyHeight: 0,
      lineBaselines: const <double>[], segmentMarks: const <GlossWordSegmentMark>[],
      placedLabels: const <PlacedChineseLabel>[],
    );
  }

  final bodyPainter = buildGlossedBodyTextPainter(
    text: text, style: effectiveBodyStyle, textScaler: textScaler,
    locale: locale, heightBehavior: heightBehavior, maxWidth: maxWidth,
  );
  final lineMetrics = bodyPainter.computeLineMetrics();
  final bodyHeight = bodyPainter.height;

  if (lineMetrics.isEmpty) {
    bodyPainter.dispose();
    return GlossParagraphLayoutPlan(
      maxWidth: maxWidth, firstLineTopPad: 0, bodyHeight: bodyHeight,
      lineBaselines: const <double>[], segmentMarks: const <GlossWordSegmentMark>[],
      placedLabels: const <PlacedChineseLabel>[],
    );
  }

  final baseBodyFs = effectiveBodyStyle.fontSize ?? 18.0;
  final scaledBodyFs = textScaler.scale(baseBodyFs);
  final glossScale = textScaler.scale(1.0).clamp(0.95, 1.2);
  final glossScaler = TextScaler.linear(glossScale);
  final baseGlossFs = glossStyle.fontSize ?? 11.0;
  final scaledGlossFs = glossScaler.scale(baseGlossFs);
  // Calibrated visible ink gap: ~3.0 logical px at default 18pt (strictly inside R2's 2..4px target).
  final targetVisibleGap = (scaledBodyFs * 0.165).clamp(2.4, 3.8);

  int resolveLineIndex(Rect selRect) {
    final cy = selRect.center.dy;
    var bestIdx = 0;
    var bestDist = double.infinity;
    for (var i = 0; i < lineMetrics.length; i++) {
      final lm = lineMetrics[i];
      final lineMid = lm.baseline - lm.ascent * 0.35;
      final dist = (cy - lineMid).abs();
      if (dist < bestDist) {
        bestDist = dist;
        bestIdx = i;
      }
    }
    return bestIdx;
  }

  // Protected bottom Y per line (descenders + any underline + tap bottom margin)
  final lineProtectedBottom = List<double>.generate(lineMetrics.length, (i) {
    final b = lineMetrics[i].baseline;
    return b + scaledBodyFs * 0.27;
  });

  final unshiftedMarks = <GlossWordSegmentMark>[];
  final rawCandidates = <RawGlossCandidateBox>[];
  final zhInkMeta = <String, ({double topInBox, double bottomInBox, double height})>{};

  ({double width, double height, double topInBox, double bottomInBox})
      measureZh(String label) {
    final gp = TextPainter(
      text: TextSpan(text: label, style: glossStyle),
      textDirection: TextDirection.ltr,
      textScaler: glossScaler,
      locale: locale,
      maxLines: 1,
    )..layout();
    final w = gp.width;
    final h = gp.height;
    final lmList = gp.computeLineMetrics();
    final gpBase = lmList.isNotEmpty ? lmList.first.baseline : h * 0.78;
    gp.dispose();
    final topInBox = math.max(0.0, gpBase - 0.85 * scaledGlossFs);
    final bottomInBox = math.min(h, gpBase + 0.13 * scaledGlossFs);
    zhInkMeta[label] = (topInBox: topInBox, bottomInBox: bottomInBox, height: h);
    return (width: w, height: h, topInBox: topInBox, bottomInBox: bottomInBox);
  }

  for (final gloss in glosses) {
    if (gloss.start < 0 || gloss.end > text.length || gloss.start >= gloss.end) {
      continue;
    }
    final selBoxes = bodyPainter
        .getBoxesForSelection(
          TextSelection(baseOffset: gloss.start, extentOffset: gloss.end),
        )
        .map((b) => b.toRect())
        .where((r) => r.right - r.left > 1.0)
        .toList(growable: false);
    if (selBoxes.isEmpty) continue;

    // Record segment marks across all wrapped segments for underlines & revisit dots
    final segRecords =
        <({Rect rect, int lineIdx, String segSurface, double inkTop, double inkBottom, double underlineY})>[];
    for (final r in selBoxes) {
      final lIdx = resolveLineIndex(r);
      final base = lineMetrics[lIdx].baseline;
      final sOff = bodyPainter
          .getPositionForOffset(Offset(r.left + 0.5, r.center.dy))
          .offset
          .clamp(gloss.start, gloss.end);
      final eOff = bodyPainter
          .getPositionForOffset(Offset(math.max(r.left + 0.5, r.right - 0.5), r.center.dy))
          .offset
          .clamp(sOff, gloss.end);
      final segStr = eOff > sOff ? text.substring(sOff, eOff) : gloss.surface;
      final inkTop = math.max(
        r.top,
        base - estimateLatinGlyphTopRatio(segStr) * scaledBodyFs,
      );
      final inkBottom = math.min(
        r.bottom,
        base + estimateLatinGlyphBottomRatio(segStr) * scaledBodyFs,
      );
      final underlineY = math.min(r.bottom - 0.8, base + scaledBodyFs * 0.25);
      lineProtectedBottom[lIdx] =
          math.max(lineProtectedBottom[lIdx], underlineY + 2.2);

      unshiftedMarks.add(
        GlossWordSegmentMark(
          gloss: gloss,
          lineIndex: lIdx,
          wordLeft: r.left,
          wordRight: r.right,
          baseline: base,
          englishInkTop: inkTop,
          englishInkBottom: inkBottom,
          underlineY: underlineY,
        ),
      );
      segRecords.add((
        rect: r,
        lineIdx: lIdx,
        segSurface: segStr,
        inkTop: inkTop,
        inkBottom: inkBottom,
        underlineY: underlineY,
      ));
    }

    // For cross-line wrapped words, pick ONE recognizable segment (`R2`: 只在可识别的一段放一次)
    var chosen = segRecords.first;
    if (segRecords.length > 1) {
      var widest = segRecords.first;
      for (final s in segRecords.skip(1)) {
        if ((s.rect.right - s.rect.left) > (widest.rect.right - widest.rect.left)) {
          widest = s;
        }
      }
      final firstW = chosen.rect.right - chosen.rect.left;
      final widestW = widest.rect.right - widest.rect.left;
      if (firstW < 28.0 || firstW < widestW * 0.65) {
        chosen = widest;
      }
    }

    if (showInlineZh &&
        gloss.kind == GlossKind.regular &&
        gloss.shortZh.trim().isNotEmpty) {
      final primary = measureZh(gloss.shortZh);
      final shortText = shortenGlossForTightSpace(gloss.shortZh);
      final compact = shortText != null ? measureZh(shortText) : null;

      final rawGlossTop =
          chosen.inkTop - targetVisibleGap - primary.bottomInBox;
      final rawGlossBottom = rawGlossTop + primary.height;
      final minAllowed = chosen.lineIdx > 0
          ? lineProtectedBottom[chosen.lineIdx - 1] + 1.5 - primary.topInBox
          : null;

      rawCandidates.add(
        RawGlossCandidateBox(
          gloss: gloss,
          wordLeft: chosen.rect.left,
          wordRight: chosen.rect.right,
          lineTop: chosen.rect.top,
          lineBottom: chosen.rect.bottom,
          glossWidth: primary.width,
          lineIndex: chosen.lineIdx,
          englishInkTop: chosen.inkTop,
          englishInkBottom: chosen.inkBottom,
          glossTop: rawGlossTop,
          glossBottom: rawGlossBottom,
          minAllowedTop: minAllowed,
          compactText: shortText,
          compactGlossWidth: compact?.width,
        ),
      );
    }
  }

  bodyPainter.dispose();

  final placedUnshifted = showInlineZh
      ? resolveNonOverlappingGlosses(
          candidates: rawCandidates,
          maxWidth: maxWidth,
          minHorizontalGap: 5.0,
        )
      : const <PlacedGlossBox>[];

  // Dynamic first-line headroom (`R2`: 首行按实际需求留白): only reserve top space if line 0 actually overflows y < 0
  var minTopNeeded = 0.0;
  for (final box in placedUnshifted) {
    if (box.gloss.kind != GlossKind.regular) continue;
    final meta = zhInkMeta[box.effectiveText];
    final visTop = box.glossTop + (meta?.topInBox ?? 0.0);
    final boxTop = math.min(box.glossTop, visTop);
    if (boxTop < minTopNeeded) {
      minTopNeeded = boxTop;
    }
  }
  final firstLineTopPad =
      minTopNeeded < 0.0 ? (-minTopNeeded + 1.0).ceilToDouble() : 0.0;

  final shiftedBaselines = lineMetrics
      .map((lm) => lm.baseline + firstLineTopPad)
      .toList(growable: false);
  final shiftedMarks = unshiftedMarks
      .map((m) => m.shiftedBy(firstLineTopPad))
      .toList(growable: false);

  final shiftedLabels = <PlacedChineseLabel>[];
  for (final p in placedUnshifted) {
    if (p.gloss.kind != GlossKind.regular) continue;
    final meta = zhInkMeta[p.effectiveText];
    final topInBox = meta?.topInBox ?? 0.0;
    final bottomInBox = meta?.bottomInBox ?? (p.glossBottom - p.glossTop);
    final boxH = meta?.height ?? (p.glossBottom - p.glossTop);
    // Re-anchor vertical top if shortened variant had slightly different metrics
    final exactRawTop = p.englishInkTop - targetVisibleGap - bottomInBox;
    final adjRawTop = math.max(p.glossTop, exactRawTop);
    final sGlossTop = adjRawTop + firstLineTopPad;
    final sGlossBottom = sGlossTop + boxH;
    final sInkTop = p.englishInkTop + firstLineTopPad;
    final sInkBottom = p.englishInkBottom + firstLineTopPad;

    final shiftedBox = PlacedGlossBox(
      gloss: p.gloss,
      displayText: p.effectiveText,
      lineIndex: p.lineIndex,
      glossLeft: p.glossLeft,
      glossRight: p.glossRight,
      glossTop: sGlossTop,
      glossBottom: sGlossBottom,
      wordLeft: p.wordLeft,
      wordRight: p.wordRight,
      lineTop: p.lineTop + firstLineTopPad,
      lineBottom: p.lineBottom + firstLineTopPad,
      englishInkTop: sInkTop,
      englishInkBottom: sInkBottom,
    );
    final visZhRect = Rect.fromLTRB(
      p.glossLeft,
      sGlossTop + topInBox,
      p.glossRight,
      sGlossTop + bottomInBox,
    );
    final tapHitRect = Rect.fromLTRB(
      math.max(0.0, p.wordLeft - 3.0),
      math.max(0.0, sInkTop - 3.0),
      math.min(maxWidth, p.wordRight + 3.0),
      sInkBottom + 3.0,
    );
    shiftedLabels.add(
      PlacedChineseLabel(
        box: shiftedBox,
        visibleZhInkRect: visZhRect,
        tapHitRect: tapHitRect,
      ),
    );
  }

  return GlossParagraphLayoutPlan(
    maxWidth: maxWidth, firstLineTopPad: firstLineTopPad, bodyHeight: bodyHeight,
    lineBaselines: shiftedBaselines, segmentMarks: shiftedMarks, placedLabels: shiftedLabels,
  );
}
