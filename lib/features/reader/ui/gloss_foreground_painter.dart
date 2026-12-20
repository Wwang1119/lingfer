import 'dart:ui' show PointMode;

import 'package:flutter/foundation.dart' show kDebugMode, listEquals;
import 'package:flutter/widgets.dart';

import '../../../app/theme/tokens.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../../vocab/domain/review_quiz_engine.dart';
import 'gloss_paragraph_layout.dart';

export 'gloss_paragraph_layout.dart'
    show
        GlossParagraphLayoutPlan,
        GlossWordSegmentMark,
        PlacedChineseLabel,
        buildGlossedBodyTextPainter,
        computeGlossParagraphLayout,
        debugGlossMetricsOverlayNotifier,
        kUnifiedParagraphHeightBehavior;

/// Paints Chinese ruby glosses snugly above actual English glyph ink (`R2`),
/// subtle solid target-word anchor underlines, amber dotted revisit underlines,
/// and optional debug calibration overlays.
class GlossForegroundPainter extends CustomPainter {
  GlossForegroundPainter({
    required this.text,
    required this.bodyStyle,
    required this.glossStyle,
    required this.heightBehavior,
    required this.revisitColor,
    required this.glosses,
    required this.textScaler,
    required this.locale,
    this.showInlineZh = true,
    this.flashingTargetWord,
    this.showDebugMetrics = false,
    this.layoutPlan,
  });

  final String text;
  final TextStyle bodyStyle;
  final TextStyle glossStyle;
  final TextHeightBehavior heightBehavior;
  final Color revisitColor;
  final List<WordGloss> glosses;
  final TextScaler textScaler;
  final Locale? locale;
  final bool showInlineZh;
  final String? flashingTargetWord;
  final bool showDebugMetrics;
  final GlossParagraphLayoutPlan? layoutPlan;

  GlossParagraphLayoutPlan resolvePlan(double maxWidth) {
    final cached = layoutPlan;
    if (cached != null && (cached.maxWidth - maxWidth).abs() < 0.5) {
      return cached;
    }
    return computeGlossParagraphLayout(
      text: text,
      effectiveBodyStyle: bodyStyle,
      glossStyle: glossStyle,
      textScaler: textScaler,
      locale: locale,
      heightBehavior: heightBehavior,
      maxWidth: maxWidth,
      glosses: glosses,
      showInlineZh: showInlineZh,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final hasTargetFlash =
        flashingTargetWord != null && flashingTargetWord!.trim().isNotEmpty;
    if ((glosses.isEmpty && !hasTargetFlash && !showDebugMetrics) ||
        size.width <= 0) {
      return;
    }

    final plan = resolvePlan(size.width);
    if (hasTargetFlash) {
      _paintFlashingTargetWord(canvas, size.width, plan.firstLineTopPad);
    }
    if (glosses.isEmpty && !showDebugMetrics) {
      return;
    }
    final glossScale = textScaler.scale(1.0).clamp(0.95, 1.2);
    final glossScaler = TextScaler.linear(glossScale);

    final dotPaint = Paint()
      ..color = revisitColor
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    final anchorColor =
        (glossStyle.color ?? revisitColor).withValues(alpha: 0.40);
    final anchorPaint = Paint()
      ..color = anchorColor
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    final readingTintPaint = Paint()..color = LingferTokens.pdfWordTintLight;

    // 1. Paint segment underlines, revisit dots, or reading-mode soft word tints
    for (final seg in plan.segmentMarks) {
      if (seg.wordRight - seg.wordLeft <= 2.0) continue;
      if (seg.gloss.kind == GlossKind.revisit) {
        var x = seg.wordLeft;
        while (x < seg.wordRight) {
          canvas.drawPoints(
            PointMode.points,
            <Offset>[Offset(x, seg.underlineY)],
            dotPaint,
          );
          x += 4.5;
        }
      } else {
        if (!showInlineZh) {
          final markRect = Rect.fromLTRB(
            seg.wordLeft - 1.0,
            seg.englishInkTop - 1.5,
            seg.wordRight + 1.0,
            seg.underlineY + 0.5,
          );
          canvas.drawRRect(
            RRect.fromRectAndRadius(markRect, const Radius.circular(2.5)),
            readingTintPaint,
          );
        }
        canvas.drawLine(
          Offset(seg.wordLeft + 0.5, seg.underlineY),
          Offset(seg.wordRight - 0.5, seg.underlineY),
          anchorPaint,
        );
      }
    }

    // 2. Paint placed non-overlapping Chinese ruby labels
    for (final item in plan.placedLabels) {
      final box = item.box;
      final label = box.effectiveText;
      if (label.isEmpty) continue;
      final gp = TextPainter(
        text: TextSpan(text: label, style: glossStyle),
        textDirection: TextDirection.ltr,
        textScaler: glossScaler,
        locale: locale,
        maxLines: 1,
      )..layout();
      gp.paint(canvas, Offset(box.glossLeft, box.glossTop));
      gp.dispose();
    }

    // 3. Optional debug metrics overlay (`R2`: 叠画英文基线、实际字形范围、中文边界和触摸框)
    if (showDebugMetrics && kDebugMode) {
      _paintDebugMetrics(canvas, size, plan);
    }
  }

  void _paintFlashingTargetWord(
    Canvas canvas,
    double maxWidth,
    double topPad,
  ) {
    final target = flashingTargetWord!.trim();
    final span = locateTargetWordSpan(
      sentence: text,
      surface: target,
      lemma: target,
    );
    if (span == null) return;

    final bodyTp = buildGlossedBodyTextPainter(
      text: text,
      style: bodyStyle,
      textScaler: textScaler,
      locale: locale,
      heightBehavior: heightBehavior,
      maxWidth: maxWidth,
    );
    final boxes = bodyTp.getBoxesForSelection(
      TextSelection(baseOffset: span.$1, extentOffset: span.$2),
    );
    bodyTp.dispose();

    final fillPaint = Paint()..color = revisitColor.withValues(alpha: 0.24);
    final borderPaint = Paint()
      ..color = revisitColor
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;

    for (final box in boxes) {
      final r = box.toRect().shift(Offset(0, topPad));
      if (r.width <= 1.0) continue;
      final pill = RRect.fromRectAndRadius(
        Rect.fromLTRB(r.left - 2.0, r.top + 1.0, r.right + 2.0, r.bottom - 1.0),
        const Radius.circular(4.0),
      );
      canvas.drawRRect(pill, fillPaint);
      canvas.drawLine(
        Offset(r.left, r.bottom - 1.0),
        Offset(r.right, r.bottom - 1.0),
        borderPaint,
      );
    }
  }

  void _paintDebugMetrics(
    Canvas canvas,
    Size size,
    GlossParagraphLayoutPlan plan,
  ) {
    final baselinePaint = Paint()
      ..color = const Color(0x99D9483B)
      ..strokeWidth = 0.8;
    for (final b in plan.lineBaselines) {
      canvas.drawLine(Offset(0, b), Offset(size.width, b), baselinePaint);
    }

    final glyphPaint = Paint()
      ..color = const Color(0xCC2E7D4F)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    for (final seg in plan.segmentMarks) {
      canvas.drawRect(
        Rect.fromLTRB(
          seg.wordLeft,
          seg.englishInkTop,
          seg.wordRight,
          seg.englishInkBottom,
        ),
        glyphPaint,
      );
    }

    final zhBoxPaint = Paint()
      ..color = const Color(0xCC1E88E5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    final hitPaint = Paint()
      ..color = const Color(0x668E24AA)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9;
    for (final item in plan.placedLabels) {
      canvas.drawRect(item.visibleZhInkRect, zhBoxPaint);
      canvas.drawRect(item.tapHitRect, hitPaint);
    }
  }

  @override
  bool shouldRepaint(covariant GlossForegroundPainter oldDelegate) {
    return oldDelegate.text != text ||
        oldDelegate.showInlineZh != showInlineZh ||
        oldDelegate.flashingTargetWord != flashingTargetWord ||
        oldDelegate.showDebugMetrics != showDebugMetrics ||
        oldDelegate.bodyStyle != bodyStyle ||
        oldDelegate.glossStyle != glossStyle ||
        oldDelegate.heightBehavior != heightBehavior ||
        oldDelegate.revisitColor != revisitColor ||
        oldDelegate.textScaler != textScaler ||
        oldDelegate.locale != locale ||
        oldDelegate.layoutPlan?.firstLineTopPad !=
            layoutPlan?.firstLineTopPad ||
        !listEquals(oldDelegate.glosses, glosses);
  }
}
