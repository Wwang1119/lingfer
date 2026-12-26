import 'package:flutter/cupertino.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../domain/review_question.dart';
import '../domain/review_quiz_engine.dart';
import 'review_answer.dart';

class ReviewPromptCard extends StatelessWidget {
  const ReviewPromptCard({
    required this.question,
    required this.lexEntry,
    required this.isRevealed,
    required this.answerKey,
    this.feedback,
    this.onJumpToSource,
    super.key,
  });
  final ReviewQuestion question;
  final LexiconEntry? lexEntry;
  final bool isRevealed;
  final GlobalKey answerKey;
  final QuizFeedback? feedback;
  final VoidCallback? onJumpToSource;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final span = question.gap;
    final compact =
        MediaQuery.sizeOf(context).width <
        LingferTokens.compactOuterWidthBreakpoint;
    return LingferSurfaceCard(
      padding: EdgeInsets.all(
        compact ? LingferTokens.space16 : LingferTokens.space24,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (span != null)
            _ClozeOrRevealedSentenceText(
              sentence: question.sentence,
              span: span,
              isRevealed: isRevealed,
            )
          else if (!isRevealed) ...[
            Text(
              question.lemma,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: LingferTokens.bodySerifFamily,
                fontFamilyFallback: LingferTokens.mixedTextFallback,
                color: palette.brand,
                fontSize: LingferTokens.fontSizePageTitle + 4,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (lexEntry?.phonetic.isNotEmpty == true)
              Text(
                '/${lexEntry!.phonetic}/',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: palette.inkSecondary,
                  fontSize: LingferTokens.fontSizeCaption,
                ),
              ),
          ] else if (question.sentence.trim().isNotEmpty)
            Text(
              question.sentence,
              style: TextStyle(
                fontFamily: LingferTokens.bodySerifFamily,
                fontFamilyFallback: LingferTokens.mixedTextFallback,
                color: palette.ink,
                fontSize: LingferTokens.fontSizeBody,
                height: 1.5,
              ),
            ),
          if (isRevealed) ...[
            if (question.sentence.trim().isNotEmpty) ...[
              const SizedBox(height: LingferTokens.space12),
              Container(height: 1, color: palette.divider),
              const SizedBox(height: LingferTokens.space12),
            ],
            ReviewAnswer(
              question: question,
              lexEntry: lexEntry,
              onJump: onJumpToSource,
              feedback: feedback,
              headingKey: answerKey,
            ),
          ],
        ],
      ),
    );
  }
}

class _ClozeOrRevealedSentenceText extends StatelessWidget {
  const _ClozeOrRevealedSentenceText({
    required this.sentence,
    required this.span,
    required this.isRevealed,
  });

  final String sentence;
  final (int, int) span;
  final bool isRevealed;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final baseStyle = TextStyle(
      fontFamily: LingferTokens.bodySerifFamily,
      fontFamilyFallback: LingferTokens.mixedTextFallback,
      color: palette.ink,
      fontSize: LingferTokens.fontSizePageTitle - 2,
      height: 1.62,
    );

    final matchedToken = sentence.substring(span.$1, span.$2);
    return Semantics(
      excludeSemantics: true,
      label: isRevealed
          ? sentence
          : sentence.replaceRange(
              span.$1,
              span.$2,
              LingferVocabStrings.reviewBlank,
            ),
      child: RichText(
        textScaler: MediaQuery.textScalerOf(context),
        key: const Key('review_prompt_sentence_richtext'),
        text: TextSpan(
          style: baseStyle,
          children: <InlineSpan>[
            if (span.$1 > 0) TextSpan(text: sentence.substring(0, span.$1)),
            if (!isRevealed)
              TextSpan(
                text: '______',
                style: baseStyle.copyWith(
                  color: palette.brand,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                ),
              )
            else
              TextSpan(
                text: matchedToken,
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
    final highlighted = isRevealed && (choice.isCorrect || isSelected);
    final tint = choice.isCorrect ? palette.success : palette.danger;
    final borderColor = highlighted ? tint : palette.divider;
    final bgColor = highlighted
        ? tint.withValues(alpha: 0.12)
        : palette.surface;
    final textColor = highlighted ? tint : palette.ink;
    final trailingIcon = choice.isCorrect
        ? CupertinoIcons.checkmark_circle_fill
        : CupertinoIcons.xmark_circle_fill;
    final correction = choice.isCorrect
        ? LingferVocabStrings.reviewCorrect
        : LingferVocabStrings.reviewWrong;
    final action = isRevealed ? null : onTap;
    return Semantics(
      button: true,
      enabled: action != null,
      selected: isSelected,
      excludeSemantics: true,
      label: [choice.text, if (highlighted) correction].join('，'),
      onTap: action,
      child: CupertinoButton(
        padding: EdgeInsets.zero,
        onPressed: action,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : LingferTokens.animationDuration,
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
                width: highlighted ? 1.5 : 1.0,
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
                if (highlighted) Icon(trailingIcon, color: textColor, size: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
