import 'dart:ui' show PointMode;

import 'package:flutter/widgets.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../lexicon/domain/gloss_selector.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../domain/gloss_layout_resolver.dart';

final RegExp _tapWordRegex = RegExp(r"[A-Za-z]+(?:['’-][A-Za-z]+)*");

/// Renders an English paragraph with non-overlapping Chinese ruby glosses above
/// words, dotted revisit underlines, and word-level tap hit-testing (`T2.6`).
class GlossedParagraphText extends StatelessWidget {
  const GlossedParagraphText({
    required this.paragraphId,
    required this.text,
    required this.glosses,
    required this.fontSize,
    required this.glossEnabled,
    required this.lexicon,
    this.isHighlighted = false,
    this.isFlashing = false,
    this.onWordTap,
    this.onCenterTap,
    this.onParagraphLongPress,
    super.key,
  });

  final String paragraphId;
  final String text;
  final List<WordGloss> glosses;
  final double fontSize;
  final bool glossEnabled;
  final LexiconDataSource lexicon;
  final bool isHighlighted;
  final bool isFlashing;
  final ValueChanged<TappedWordContext>? onWordTap;
  final VoidCallback? onCenterTap;
  final VoidCallback? onParagraphLongPress;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final hasRegularGloss =
        glossEnabled && glosses.any((g) => g.kind == GlossKind.regular);
    final lineHeight = hasRegularGloss
        ? LingferTokens.readerLineHeightGlossed
        : LingferTokens.readerLineHeightPlain;
    final topHeadroom = hasRegularGloss ? LingferTokens.space12 : 0.0;

    final bodyStyle = TextStyle(
      fontFamily: LingferTokens.bodySerifFamily,
      fontSize: fontSize,
      height: lineHeight,
      color: palette.ink,
    );
    final glossStyle = TextStyle(
      fontFamily: LingferTokens.glossFontFamily,
      fontSize: LingferTokens.fontSizeGloss,
      height: 1.1,
      color: palette.gloss,
    );

    return AnimatedContainer(
      duration: LingferTokens.animationDuration,
      curve: LingferTokens.animationCurve,
      padding: EdgeInsets.only(
        top: topHeadroom + LingferTokens.space4,
        bottom: LingferTokens.space4,
      ),
      decoration: BoxDecoration(
        color: isFlashing || isHighlighted ? palette.highlight : null,
        borderRadius: BorderRadius.circular(LingferTokens.space4),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxWidth = constraints.maxWidth;
          return _InteractiveParagraphCanvas(
            paragraphId: paragraphId,
            text: text,
            bodyStyle: bodyStyle,
            glossStyle: glossStyle,
            revisitColor: palette.revisit,
            glosses: glosses,
            maxWidth: maxWidth,
            lexicon: lexicon,
            onWordTap: onWordTap,
            onFallbackTap: onCenterTap,
            onLongPress: onParagraphLongPress,
          );
        },
      ),
    );
  }
}

class _InteractiveParagraphCanvas extends StatelessWidget {
  const _InteractiveParagraphCanvas({
    required this.paragraphId,
    required this.text,
    required this.bodyStyle,
    required this.glossStyle,
    required this.revisitColor,
    required this.glosses,
    required this.maxWidth,
    required this.lexicon,
    this.onWordTap,
    this.onFallbackTap,
    this.onLongPress,
  });

  final String paragraphId;
  final String text;
  final TextStyle bodyStyle;
  final TextStyle glossStyle;
  final Color revisitColor;
  final List<WordGloss> glosses;
  final double maxWidth;
  final LexiconDataSource lexicon;
  final ValueChanged<TappedWordContext>? onWordTap;
  final VoidCallback? onFallbackTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final textScaler = MediaQuery.textScalerOf(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: onLongPress,
      onTapUp: (details) => _handleTap(details.localPosition, textScaler),
      child: CustomPaint(
        foregroundPainter: _GlossForegroundPainter(
          text: text,
          bodyStyle: bodyStyle,
          glossStyle: glossStyle,
          revisitColor: revisitColor,
          glosses: glosses,
          textScaler: textScaler,
        ),
        child: Text(
          text,
          style: bodyStyle,
        ),
      ),
    );
  }

  void _handleTap(Offset localPosition, TextScaler textScaler) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: bodyStyle),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
    )..layout(maxWidth: maxWidth);

    final pos = painter.getPositionForOffset(localPosition);
    final offset = pos.offset;
    painter.dispose();

    for (final match in _tapWordRegex.allMatches(text)) {
      if (offset >= match.start && offset <= match.end) {
        final boxes = _wordBoxes(match.start, match.end, textScaler);
        final hitBox = boxes.any(
          (rect) => rect.inflate(LingferTokens.space4).contains(localPosition),
        );
        if (hitBox && onWordTap != null) {
          final surface = text.substring(match.start, match.end);
          final resolved = resolveWordInLexicon(
            surface: surface,
            isSentenceStart: match.start == 0,
            lexicon: lexicon,
          );
          final lemma = resolved?.lemma ?? surface.toLowerCase();
          onWordTap!(
            TappedWordContext(
              surface: surface,
              lemma: lemma,
              sentence: extractSentenceAroundOffset(text, match.start),
              paragraphId: paragraphId,
              entry: resolved?.entry,
            ),
          );
          return;
        }
      }
    }
    onFallbackTap?.call();
  }

  List<Rect> _wordBoxes(int start, int end, TextScaler textScaler) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: bodyStyle),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
    )..layout(maxWidth: maxWidth);
    final boxes = painter
        .getBoxesForSelection(TextSelection(baseOffset: start, extentOffset: end))
        .map((b) => b.toRect())
        .toList();
    painter.dispose();
    return boxes;
  }
}

class _GlossForegroundPainter extends CustomPainter {
  _GlossForegroundPainter({
    required this.text,
    required this.bodyStyle,
    required this.glossStyle,
    required this.revisitColor,
    required this.glosses,
    required this.textScaler,
  });

  final String text;
  final TextStyle bodyStyle;
  final TextStyle glossStyle;
  final Color revisitColor;
  final List<WordGloss> glosses;
  final TextScaler textScaler;

  @override
  void paint(Canvas canvas, Size size) {
    if (glosses.isEmpty || size.width <= 0) {
      return;
    }

    final bodyPainter = TextPainter(
      text: TextSpan(text: text, style: bodyStyle),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
    )..layout(maxWidth: size.width);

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
      if (gloss.kind == GlossKind.regular && gloss.shortZh.isNotEmpty) {
        final gp = TextPainter(
          text: TextSpan(text: gloss.shortZh, style: glossStyle),
          textDirection: TextDirection.ltr,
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

    final placed = resolveNonOverlappingGlosses(
      candidates: rawCandidates,
      maxWidth: size.width,
    );

    final dotPaint = Paint()
      ..color = revisitColor
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;

    for (final box in placed) {
      if (box.gloss.kind == GlossKind.revisit) {
        final y = box.lineBottom - 2.0;
        var x = box.wordLeft;
        while (x < box.wordRight) {
          canvas.drawPoints(
            PointMode.points,
            <Offset>[Offset(x, y)],
            dotPaint,
          );
          x += 4.0;
        }
      } else {
        final gp = labelPainters[box.gloss];
        if (gp != null) {
          final y = box.lineTop - gp.height * 0.35;
          gp.paint(canvas, Offset(box.glossLeft, y));
        }
      }
    }

    for (final gp in labelPainters.values) {
      gp.dispose();
    }
    bodyPainter.dispose();
  }

  @override
  bool shouldRepaint(covariant _GlossForegroundPainter oldDelegate) {
    return oldDelegate.text != text ||
        oldDelegate.bodyStyle != bodyStyle ||
        oldDelegate.glossStyle != glossStyle ||
        oldDelegate.revisitColor != revisitColor ||
        oldDelegate.glosses != glosses ||
        oldDelegate.textScaler != textScaler;
  }
}
