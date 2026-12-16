import 'package:flutter/widgets.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../lexicon/domain/gloss_selector.dart';
import '../../lexicon/domain/lexicon_models.dart';
import 'gloss_foreground_painter.dart';

final RegExp _tapWordRegex = RegExp(r"[A-Za-z]+(?:['’-][A-Za-z]+)*");
final RegExp _figureCitationRegex = RegExp(
  r'\b(Figure|Fig\.?|Table)\s+(\d+)\b',
  caseSensitive: false,
);

const TextHeightBehavior _kGlossedHeightBehavior = TextHeightBehavior(
  applyHeightToFirstAscent: true,
  applyHeightToLastDescent: false,
  leadingDistribution: TextLeadingDistribution.even,
);

const TextHeightBehavior _kPlainHeightBehavior = TextHeightBehavior(
  applyHeightToFirstAscent: false,
  applyHeightToLastDescent: false,
  leadingDistribution: TextLeadingDistribution.even,
);

/// Renders an English paragraph with non-overlapping Chinese ruby glosses
/// centered strictly above target words, subtle target-word anchor underlines,
/// dotted revisit underlines, and exact word-level tap hit-testing (`T2.6`).
class GlossedParagraphText extends StatelessWidget {
  const GlossedParagraphText({
    required this.paragraphId,
    required this.text,
    required this.glosses,
    required this.fontSize,
    required this.glossEnabled,
    required this.lexicon,
    this.showWordMarks = true,
    this.isHighlighted = false,
    this.isFlashing = false,
    this.onWordTap,
    this.onFigureCitationTap,
    this.onCenterTap,
    this.onParagraphLongPress,
    super.key,
  });

  final String paragraphId;
  final String text;
  final List<WordGloss> glosses;
  final double fontSize;
  /// Controls whether inline Chinese ruby glosses are painted above words (`showInlineZh`).
  final bool glossEnabled;
  /// Controls whether word marks (soft tint / underline / revisit dots) are painted (`Stage G1`).
  final bool showWordMarks;
  final LexiconDataSource lexicon;
  final bool isHighlighted;
  final bool isFlashing;
  final ValueChanged<TappedWordContext>? onWordTap;
  final void Function(String kind, int number)? onFigureCitationTap;
  final VoidCallback? onCenterTap;
  final VoidCallback? onParagraphLongPress;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final activeGlosses = showWordMarks ? glosses : const <WordGloss>[];
    final hasRegularGloss = glossEnabled &&
        activeGlosses.any((g) => g.kind == GlossKind.regular);
    final lineHeight = hasRegularGloss
        ? LingferTokens.readerLineHeightGlossed
        : LingferTokens.readerLineHeightPlain;
    final heightBehavior =
        hasRegularGloss ? _kGlossedHeightBehavior : _kPlainHeightBehavior;
    final topHeadroom = hasRegularGloss ? LingferTokens.space12 : 0.0;

    final bodyStyle = TextStyle(
      fontFamily: LingferTokens.bodySerifFamily,
      fontSize: fontSize,
      height: lineHeight,
      letterSpacing: 0.0,
      wordSpacing: 0.0,
      color: palette.ink,
    );
    final glossStyle = TextStyle(
      fontFamily: LingferTokens.glossFontFamily,
      fontFamilyFallback: const <String>[
        'PingFang SC',
        'Noto Sans CJK SC',
        'sans-serif',
      ],
      fontSize: LingferTokens.fontSizeGloss,
      height: 1.1,
      letterSpacing: 0.0,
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
          return _InteractiveParagraphCanvas(
            paragraphId: paragraphId,
            text: text,
            bodyStyle: bodyStyle,
            glossStyle: glossStyle,
            heightBehavior: heightBehavior,
            revisitColor: palette.revisit,
            glosses: activeGlosses,
            showInlineZh: glossEnabled,
            maxWidth: constraints.maxWidth,
            lexicon: lexicon,
            onWordTap: onWordTap,
            onFigureCitationTap: onFigureCitationTap,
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
    required this.heightBehavior,
    required this.revisitColor,
    required this.glosses,
    required this.showInlineZh,
    required this.maxWidth,
    required this.lexicon,
    this.onWordTap,
    this.onFigureCitationTap,
    this.onFallbackTap,
    this.onLongPress,
  });

  final String paragraphId;
  final String text;
  final TextStyle bodyStyle;
  final TextStyle glossStyle;
  final TextHeightBehavior heightBehavior;
  final Color revisitColor;
  final List<WordGloss> glosses;
  final bool showInlineZh;
  final double maxWidth;
  final LexiconDataSource lexicon;
  final ValueChanged<TappedWordContext>? onWordTap;
  final void Function(String kind, int number)? onFigureCitationTap;
  final VoidCallback? onFallbackTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final textScaler = MediaQuery.textScalerOf(context);
    final locale = Localizations.maybeLocaleOf(context);
    var effectiveBodyStyle = DefaultTextStyle.of(context)
        .style
        .merge(bodyStyle)
        .copyWith(letterSpacing: 0.0, wordSpacing: 0.0);
    if (MediaQuery.boldTextOf(context)) {
      effectiveBodyStyle =
          effectiveBodyStyle.copyWith(fontWeight: FontWeight.bold);
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: onLongPress,
      onTapUp: (details) => _handleTap(
        localPosition: details.localPosition,
        effectiveBodyStyle: effectiveBodyStyle,
        textScaler: textScaler,
        locale: locale,
      ),
      child: CustomPaint(
        foregroundPainter: GlossForegroundPainter(
          text: text,
          bodyStyle: effectiveBodyStyle,
          glossStyle: glossStyle,
          heightBehavior: heightBehavior,
          revisitColor: revisitColor,
          glosses: glosses,
          textScaler: textScaler,
          locale: locale,
          showInlineZh: showInlineZh,
        ),
        child: Text(
          text,
          style: effectiveBodyStyle,
          textAlign: TextAlign.left,
          textDirection: TextDirection.ltr,
          textScaler: textScaler,
          locale: locale,
          textWidthBasis: TextWidthBasis.parent,
          textHeightBehavior: heightBehavior,
        ),
      ),
    );
  }

  void _handleTap({
    required Offset localPosition,
    required TextStyle effectiveBodyStyle,
    required TextScaler textScaler,
    required Locale? locale,
  }) {
    final painter = buildGlossedBodyTextPainter(
      text: text,
      style: effectiveBodyStyle,
      textScaler: textScaler,
      locale: locale,
      heightBehavior: heightBehavior,
      maxWidth: maxWidth,
    );

    final offset = painter.getPositionForOffset(localPosition).offset;
    if (onFigureCitationTap != null) {
      for (final figMatch in _figureCitationRegex.allMatches(text)) {
        if (offset >= figMatch.start && offset <= figMatch.end) {
          final kindRaw = (figMatch.group(1) ?? 'Figure').toLowerCase();
          final numVal = int.tryParse(figMatch.group(2) ?? '');
          if (numVal != null) {
            painter.dispose();
            onFigureCitationTap!(
              kindRaw.startsWith('tab') ? 'table' : 'figure',
              numVal,
            );
            return;
          }
        }
      }
    }
    for (final match in _tapWordRegex.allMatches(text)) {
      if (offset >= match.start && offset <= match.end) {
        final boxes = painter
            .getBoxesForSelection(
              TextSelection(baseOffset: match.start, extentOffset: match.end),
            )
            .map((b) => b.toRect());
        final hit = boxes.any(
          (rect) => rect.inflate(LingferTokens.space4).contains(localPosition),
        );
        if (hit && onWordTap != null) {
          painter.dispose();
          final surface = text.substring(match.start, match.end);
          final resolved = resolveWordInLexicon(
            surface: surface,
            isSentenceStart: match.start == 0,
            lexicon: lexicon,
          );
          onWordTap!(
            TappedWordContext(
              surface: surface,
              lemma: resolved?.lemma ?? surface.toLowerCase(),
              sentence: extractSentenceAroundOffset(text, match.start),
              paragraphId: paragraphId,
              entry: resolved?.entry,
            ),
          );
          return;
        }
      }
    }
    painter.dispose();
    onFallbackTap?.call();
  }
}
