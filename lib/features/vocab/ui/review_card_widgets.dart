import 'package:flutter/cupertino.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/vocab_dao.dart';
import '../../../shared/widgets/widgets.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../domain/review_quiz_engine.dart';

/// Renders the sentence context (with highlighted target word) or the A1
/// word+phonetic fallback when a saved word has no usable context sentence.
class ReviewPromptCard extends StatelessWidget {
  const ReviewPromptCard({
    required this.item,
    required this.lexEntry,
    required this.isRevealed,
    super.key,
  });

  final VocabWithSource item;
  final LexiconEntry? lexEntry;
  final bool isRevealed;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final entry = item.entry;
    final hasSentence = hasUsableContextSentence(entry.sentence);
    final phonetic = lexEntry?.phonetic ?? '';

    return LingferSurfaceCard(
      padding: const EdgeInsets.all(LingferTokens.space24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Align(
            alignment: Alignment.centerLeft,
            child: LingferLevelBadge(
              label: LingferStrings.reviewFromBook(item.bookTitle),
            ),
          ),
          const SizedBox(height: LingferTokens.space16),
          if (hasSentence)
            _HighlightedSentenceText(
              sentence: entry.sentence,
              surface: entry.surface,
              lemma: entry.lemma,
            )
          else
            Column(
              children: <Widget>[
                Text(
                  entry.lemma,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: LingferTokens.bodySerifFamily,
                    color: palette.brand,
                    fontSize: LingferTokens.fontSizePageTitle + 4,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (phonetic.isNotEmpty) ...<Widget>[
                  const SizedBox(height: LingferTokens.space4),
                  Text(
                    '/$phonetic/',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: palette.inkSecondary,
                      fontSize: LingferTokens.fontSizeCaption,
                    ),
                  ),
                ],
                const SizedBox(height: LingferTokens.space8),
                Text(
                  LingferStrings.reviewNoSentenceHint,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: palette.inkSecondary,
                    fontSize: LingferTokens.fontSizeCaption,
                  ),
                ),
              ],
            ),
          if (isRevealed) ...<Widget>[
            const SizedBox(height: LingferTokens.space16),
            Container(height: 1, color: palette.divider),
            const SizedBox(height: LingferTokens.space16),
            Row(
              children: <Widget>[
                Flexible(
                  child: Text(
                    entry.lemma,
                    style: TextStyle(
                      fontFamily: LingferTokens.bodySerifFamily,
                      color: palette.brand,
                      fontSize: LingferTokens.fontSizeCardTitle,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (phonetic.isNotEmpty) ...<Widget>[
                  const SizedBox(width: LingferTokens.space8),
                  Text(
                    '/$phonetic/',
                    style: TextStyle(
                      color: palette.inkSecondary,
                      fontSize: LingferTokens.fontSizeCaption,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: LingferTokens.space8),
            Text(
              entry.contextSense.trim().isNotEmpty
                  ? '${entry.contextSense}\n${entry.dictSense}'
                  : (entry.dictSense.isNotEmpty
                      ? entry.dictSense
                      : (lexEntry?.fullZh ?? LingferStrings.wordNotInDictionary)),
              style: TextStyle(
                color: palette.ink,
                fontSize: LingferTokens.fontSizeBody,
                height: 1.45,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _HighlightedSentenceText extends StatelessWidget {
  const _HighlightedSentenceText({
    required this.sentence,
    required this.surface,
    required this.lemma,
  });

  final String sentence;
  final String surface;
  final String lemma;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final span = locateTargetWordSpan(
      sentence: sentence,
      surface: surface,
      lemma: lemma,
    );
    final baseStyle = TextStyle(
      fontFamily: LingferTokens.bodySerifFamily,
      color: palette.ink,
      fontSize: LingferTokens.fontSizePageTitle - 2,
      height: 1.6,
    );

    if (span == null) {
      return Text(sentence, style: baseStyle);
    }

    return RichText(
      text: TextSpan(
        style: baseStyle,
        children: <InlineSpan>[
          if (span.$1 > 0) TextSpan(text: sentence.substring(0, span.$1)),
          TextSpan(
            text: sentence.substring(span.$1, span.$2),
            style: baseStyle.copyWith(
              color: palette.brand,
              fontWeight: FontWeight.w700,
              decoration: TextDecoration.underline,
              decorationColor: palette.revisit,
              decorationThickness: 2.0,
            ),
          ),
          if (span.$2 < sentence.length)
            TextSpan(text: sentence.substring(span.$2)),
        ],
      ),
    );
  }
}

/// Full-width (`>= 48dp`) option card for 4-choice contextual meaning quiz (`A4`).
class ReviewChoiceTile extends StatelessWidget {
  const ReviewChoiceTile({
    required this.choice,
    required this.isRevealed,
    required this.isSelected,
    required this.onTap,
    super.key,
  });

  final QuizChoice choice;
  final bool isRevealed;
  final bool isSelected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    Color borderColor = palette.divider;
    Color bgColor = palette.surface;
    Color textColor = palette.ink;
    IconData? trailingIcon;

    if (isRevealed) {
      if (choice.isCorrect) {
        borderColor = palette.success;
        bgColor = palette.success.withValues(alpha: 0.12);
        textColor = palette.success;
        trailingIcon = CupertinoIcons.checkmark_circle_fill;
      } else if (isSelected) {
        borderColor = palette.danger;
        bgColor = palette.danger.withValues(alpha: 0.12);
        textColor = palette.danger;
        trailingIcon = CupertinoIcons.xmark_circle_fill;
      }
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: AnimatedContainer(
          duration: LingferTokens.animationDuration,
          curve: LingferTokens.animationCurve,
          padding: const EdgeInsets.symmetric(
            horizontal: LingferTokens.space16,
            vertical: LingferTokens.space12,
          ),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(LingferTokens.cardRadius),
            border: Border.all(
              color: borderColor,
              width: isRevealed && (choice.isCorrect || isSelected) ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  choice.text,
                  style: TextStyle(
                    color: textColor,
                    fontSize: LingferTokens.fontSizeBody,
                    fontWeight: isRevealed && choice.isCorrect
                        ? FontWeight.w600
                        : FontWeight.normal,
                  ),
                ),
              ),
              if (trailingIcon != null)
                Icon(trailingIcon, color: textColor, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}
