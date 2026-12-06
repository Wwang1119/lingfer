import 'dart:ui' show PointMode;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';

import '../../../app/theme/tokens.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../domain/gloss_layout_resolver.dart';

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

/// Paints Chinese ruby glosses strictly above target words, subtle solid
/// target-word anchor underlines, and amber dotted revisit underlines.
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

  @override
  void paint(Canvas canvas, Size size) {
    if (glosses.isEmpty || size.width <= 0) {
      return;
    }

    final bodyPainter = buildGlossedBodyTextPainter(
      text: text,
      style: bodyStyle,
      textScaler: textScaler,
      locale: locale,
      heightBehavior: heightBehavior,
      maxWidth: size.width,
    );

    final glossScale = textScaler.scale(1.0).clamp(0.95, 1.2);
    final glossScaler = TextScaler.linear(glossScale);
    final rawCandidates = <RawGlossCandidateBox>[];
    final labelPainters = <WordGloss, TextPainter>{};

    for (final gloss in glosses) {
      if (gloss.start < 0 || gloss.end > text.length || gloss.start >= gloss.end) {
        continue;
      }
      final boxes = bodyPainter.getBoxesForSelection(
        TextSelection(baseOffset: gloss.start, extentOffset: gloss.end),
      );
      if (boxes.isEmpty) {
        continue;
      }
      final firstBox = boxes.first.toRect();
      var glossWidth = 0.0;
      if (showInlineZh &&
          gloss.kind == GlossKind.regular &&
          gloss.shortZh.isNotEmpty) {
        final gp = TextPainter(
          text: TextSpan(text: gloss.shortZh, style: glossStyle),
          textDirection: TextDirection.ltr,
          textScaler: glossScaler,
          locale: locale,
          maxLines: 1,
        )..layout();
        labelPainters[gloss] = gp;
        glossWidth = gp.width;
      }

      rawCandidates.add(
        RawGlossCandidateBox(
          gloss: gloss,
          wordLeft: firstBox.left,
          wordRight: firstBox.right,
          lineTop: firstBox.top,
          lineBottom: firstBox.bottom,
          glossWidth: glossWidth,
        ),
      );
    }

    final placed = showInlineZh
        ? resolveNonOverlappingGlosses(
            candidates: rawCandidates,
            maxWidth: size.width,
            minHorizontalGap: 6.0,
          )
        : rawCandidates
            .map(
              (c) => PlacedGlossBox(
                gloss: c.gloss,
                wordLeft: c.wordLeft,
                wordRight: c.wordRight,
                lineTop: c.lineTop,
                lineBottom: c.lineBottom,
                glossLeft: c.wordLeft,
                glossRight: c.wordLeft,
              ),
            )
            .toList(growable: false);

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

    for (final box in placed) {
      if (box.gloss.kind == GlossKind.revisit) {
        final y = box.lineBottom - 1.0;
        var x = box.wordLeft;
        while (x < box.wordRight) {
          canvas.drawPoints(
            PointMode.points,
            <Offset>[Offset(x, y)],
            dotPaint,
          );
          x += 4.5;
        }
      } else {
        final gp = labelPainters[box.gloss];
        if (box.wordRight - box.wordLeft > 2.0) {
          if (!showInlineZh) {
            final markRect = Rect.fromLTRB(
              box.wordLeft - 1.0,
              box.lineTop + 1.5,
              box.wordRight + 1.0,
              box.lineBottom - 0.5,
            );
            canvas.drawRRect(
              RRect.fromRectAndRadius(markRect, const Radius.circular(2.5)),
              Paint()..color = LingferTokens.pdfWordTintLight,
            );
          }
          final underlineY = box.lineBottom - 1.0;
          canvas.drawLine(
            Offset(box.wordLeft + 0.5, underlineY),
            Offset(box.wordRight - 0.5, underlineY),
            anchorPaint,
          );
        }
        if (gp != null) {
          final glossTop = box.lineTop - gp.height - 2.5;
          gp.paint(canvas, Offset(box.glossLeft, glossTop));
        }
      }
    }

    for (final gp in labelPainters.values) {
      gp.dispose();
    }
    bodyPainter.dispose();
  }

  @override
  bool shouldRepaint(covariant GlossForegroundPainter oldDelegate) {
    return oldDelegate.text != text ||
        oldDelegate.showInlineZh != showInlineZh ||
        oldDelegate.bodyStyle != bodyStyle ||
        oldDelegate.glossStyle != glossStyle ||
        oldDelegate.heightBehavior != heightBehavior ||
        oldDelegate.revisitColor != revisitColor ||
        oldDelegate.textScaler != textScaler ||
        oldDelegate.locale != locale ||
        !listEquals(oldDelegate.glosses, glosses);
  }
}
