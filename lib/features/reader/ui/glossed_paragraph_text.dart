import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/widgets.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../lexicon/domain/gloss_selector.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../domain/gloss_layout_resolver.dart';
import 'gloss_foreground_painter.dart';
import 'reader_body_style.dart';

final RegExp _tapWordRegex = RegExp(r"[A-Za-z]+(?:['’-][A-Za-z]+)*");
final RegExp _figureCitationRegex = RegExp(
  r'\b(Figure|Fig\.?|Table)\s+(\d+)\b',
  caseSensitive: false,
);

/// Renders an English paragraph with non-overlapping Chinese ruby glosses
/// positioned snugly above actual English glyph ink (`T2.6` & `R2`), dynamic
/// first-line headroom, subtle target-word anchor underlines, dotted revisit
/// underlines, and exact word-level tap hit-testing.
class GlossedParagraphText extends StatelessWidget {
  const GlossedParagraphText({
    required this.paragraphId,
    required this.text,
    required this.glosses,
    required this.fontSize,
    this.lineSpacingDelta = 0,
    this.sourceText,
    this.sourceOffset = 0,
    this.reserveGlossSpace = false,
    this.bodyKey,
    required this.glossEnabled,
    required this.lexicon,
    this.showWordMarks = true,
    this.isHighlighted = false,
    this.isFlashing = false,
    this.flashingTargetWord,
    this.debugShowMetrics = false,
    this.onWordTap,
    this.onFigureCitationTap,
    this.onCenterTap,
    this.onParagraphLongPress,
    super.key,
  });

  final String paragraphId;
  final String text;
  final List<WordGloss> glosses;
  final double fontSize, lineSpacingDelta;
  final String? sourceText;
  final int sourceOffset;
  final bool reserveGlossSpace;
  final Key? bodyKey;

  /// Controls whether inline Chinese ruby glosses are painted above words (`showInlineZh`).
  final bool glossEnabled;

  /// Controls whether word marks (soft tint / underline / revisit dots) are painted (`Stage G1`).
  final bool showWordMarks;
  final LexiconDataSource lexicon;
  final bool isHighlighted;
  final bool isFlashing;
  final String? flashingTargetWord;
  final bool debugShowMetrics;
  final ValueChanged<TappedWordContext>? onWordTap;
  final void Function(String kind, int number)? onFigureCitationTap;
  final VoidCallback? onCenterTap;
  final VoidCallback? onParagraphLongPress;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final activeGlosses = showWordMarks ? glosses : const <WordGloss>[];
    final hasRegularGloss =
        glossEnabled &&
        (reserveGlossSpace ||
            activeGlosses.any((g) => g.kind == GlossKind.regular));
    final bodyStyle = readerBodyStyle(
      context,
      fontSize: fontSize,
      lineSpacingDelta: lineSpacingDelta,
      glossed: hasRegularGloss,
    );
    final glossStyle = TextStyle(
      fontFamily: LingferTokens.glossFontFamily,
      fontFamilyFallback: const <String>[
        'PingFang SC',
        'Noto Sans CJK SC',
        'sans-serif',
      ],
      fontSize: LingferTokens.fontSizeGloss,
      height: 1.05,
      letterSpacing: 0.0,
      color: palette.gloss,
    );

    Widget buildCanvas(bool showDebug) {
      return LayoutBuilder(
        builder: (context, constraints) {
          return _InteractiveParagraphCanvas(
            paragraphId: paragraphId,
            text: text,
            bodyStyle: bodyStyle,
            sourceText: sourceText ?? text,
            sourceOffset: sourceOffset,
            bodyKey: bodyKey,
            reserveTop: reserveGlossSpace && glossEnabled
                ? readerGlossHeadroom(MediaQuery.textScalerOf(context))
                : 0,
            glossStyle: glossStyle,
            heightBehavior: kUnifiedParagraphHeightBehavior,
            revisitColor: palette.revisit,
            glosses: activeGlosses,
            showInlineZh: glossEnabled,
            flashingTargetWord: flashingTargetWord,
            showDebugMetrics: showDebug,
            maxWidth: constraints.maxWidth,
            lexicon: lexicon,
            onWordTap: onWordTap,
            onFigureCitationTap: onFigureCitationTap,
            onFallbackTap: onCenterTap,
            onLongPress: onParagraphLongPress,
          );
        },
      );
    }

    return AnimatedContainer(
      duration: LingferTokens.animationDuration,
      curve: LingferTokens.animationCurve,
      padding: const EdgeInsets.symmetric(vertical: LingferTokens.space4),
      decoration: BoxDecoration(
        color: isFlashing || isHighlighted ? palette.highlight : null,
        borderRadius: BorderRadius.circular(LingferTokens.space4),
      ),
      child: kDebugMode
          ? ValueListenableBuilder<bool>(
              valueListenable: debugGlossMetricsOverlayNotifier,
              builder: (_, globalDbg, _) =>
                  buildCanvas(debugShowMetrics || globalDbg),
            )
          : buildCanvas(false),
    );
  }
}

class _InteractiveParagraphCanvas extends StatelessWidget {
  const _InteractiveParagraphCanvas({
    required this.paragraphId,
    required this.text,
    required this.bodyStyle,
    required this.sourceText,
    required this.sourceOffset,
    required this.reserveTop,
    this.bodyKey,
    required this.glossStyle,
    required this.heightBehavior,
    required this.revisitColor,
    required this.glosses,
    required this.showInlineZh,
    required this.showDebugMetrics,
    required this.maxWidth,
    required this.lexicon,
    this.flashingTargetWord,
    this.onWordTap,
    this.onFigureCitationTap,
    this.onFallbackTap,
    this.onLongPress,
  });

  final String paragraphId;
  final String text;
  final TextStyle bodyStyle;
  final String sourceText;
  final int sourceOffset;
  final double reserveTop;
  final Key? bodyKey;
  final TextStyle glossStyle;
  final TextHeightBehavior heightBehavior;
  final Color revisitColor;
  final List<WordGloss> glosses;
  final bool showInlineZh;
  final String? flashingTargetWord;
  final bool showDebugMetrics;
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
    final effectiveBodyStyle = bodyStyle;

    final plan = computeGlossParagraphLayout(
      text: text,
      effectiveBodyStyle: effectiveBodyStyle,
      glossStyle: glossStyle,
      textScaler: textScaler,
      locale: locale,
      heightBehavior: heightBehavior,
      maxWidth: maxWidth,
      glosses: glosses,
      showInlineZh: showInlineZh,
    );

    return Padding(
      padding: EdgeInsets.only(
        top: (reserveTop - plan.firstLineTopPad).clamp(0.0, reserveTop),
      ),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onLongPress: onLongPress,
        onTapUp: (details) => _handleTap(
          localPosition: details.localPosition,
          effectiveBodyStyle: effectiveBodyStyle,
          textScaler: textScaler,
          locale: locale,
          plan: plan,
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
            flashingTargetWord: flashingTargetWord,
            showDebugMetrics: showDebugMetrics,
            layoutPlan: plan,
          ),
          child: Padding(
            padding: EdgeInsets.only(top: plan.firstLineTopPad),
            child: Text(
              text,
              key: bodyKey,
              style: effectiveBodyStyle,
              textAlign: TextAlign.left,
              textDirection: TextDirection.ltr,
              textScaler: textScaler,
              locale: locale,
              textWidthBasis: TextWidthBasis.parent,
              textHeightBehavior: heightBehavior,
            ),
          ),
        ),
      ),
    );
  }

  void _emitTappedWord(String surface, int wordStart) {
    if (onWordTap == null) return;
    var absolute = sourceOffset + wordStart;
    if (sourceText.length != text.length &&
        (wordStart == 0 || wordStart + surface.length == text.length)) {
      final from = (absolute - 80).clamp(0, sourceText.length);
      final to = (absolute + surface.length + 80).clamp(0, sourceText.length);
      for (final word in _tapWordRegex.allMatches(
        sourceText.substring(from, to),
      )) {
        if (word.start + from <= absolute && word.end + from > absolute) {
          absolute = word.start + from;
          surface = word.group(0)!;
          break;
        }
      }
    }
    final resolved = resolveWordInLexicon(
      surface: surface,
      isSentenceStart: absolute == 0,
      lexicon: lexicon,
    );
    onWordTap!(
      TappedWordContext(
        surface: surface,
        lemma: resolved?.lemma ?? surface.toLowerCase(),
        sentence: extractSentenceAroundOffset(sourceText, absolute),
        paragraphId: paragraphId,
        entry: resolved?.entry,
      ),
    );
  }

  void _handleTap({
    required Offset localPosition,
    required TextStyle effectiveBodyStyle,
    required TextScaler textScaler,
    required Locale? locale,
    required GlossParagraphLayoutPlan plan,
  }) {
    if (onWordTap != null) {
      for (final item in plan.placedLabels) {
        if (item.visibleZhInkRect.inflate(2.5).contains(localPosition) ||
            item.tapHitRect.contains(localPosition)) {
          _emitTappedWord(item.box.gloss.surface, item.box.gloss.start);
          return;
        }
      }
    }

    final bodyPos = Offset(
      localPosition.dx,
      (localPosition.dy - plan.firstLineTopPad).clamp(0.0, plan.bodyHeight),
    );
    final painter = buildGlossedBodyTextPainter(
      text: text,
      style: effectiveBodyStyle,
      textScaler: textScaler,
      locale: locale,
      heightBehavior: heightBehavior,
      maxWidth: maxWidth,
    );

    final offset = painter.getPositionForOffset(bodyPos).offset;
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

    final scaledFs = textScaler.scale(effectiveBodyStyle.fontSize ?? 18.0);
    final lms = painter.computeLineMetrics();
    for (final match in _tapWordRegex.allMatches(text)) {
      if (offset >= match.start && offset <= match.end) {
        final surface = text.substring(match.start, match.end);
        final boxes = painter
            .getBoxesForSelection(
              TextSelection(baseOffset: match.start, extentOffset: match.end),
            )
            .map((b) => b.toRect());
        final hit = boxes.any((rect) {
          var base = rect.bottom - scaledFs * 0.25;
          for (final lm in lms) {
            if ((lm.baseline - lm.ascent * 0.35 - rect.center.dy).abs() <
                scaledFs * 1.3) {
              base = lm.baseline;
              break;
            }
          }
          final inkTop =
              base - estimateLatinGlyphTopRatio(surface) * scaledFs - 4.0;
          final inkBottom =
              base + estimateLatinGlyphBottomRatio(surface) * scaledFs + 4.0;
          final tightHit = Rect.fromLTRB(
            rect.left - LingferTokens.space4,
            inkTop,
            rect.right + LingferTokens.space4,
            inkBottom,
          );
          return tightHit.contains(bodyPos);
        });
        if (hit && onWordTap != null) {
          painter.dispose();
          _emitTappedWord(surface, match.start);
          return;
        }
      }
    }
    painter.dispose();
    onFallbackTap?.call();
  }
}
