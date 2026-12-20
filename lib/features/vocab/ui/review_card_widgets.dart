import 'package:flutter/cupertino.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/tables.dart';
import '../../../core/db/vocab_dao.dart';
import '../../../shared/widgets/widgets.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../domain/review_quiz_engine.dart';
import 'vocab_source_and_edit_sheets.dart';

/// Renders the user's own sentence context with target-word cloze blanking
/// BEFORE first answer, and reveals contextual meaning, original surface word,
/// other saved contexts, and clickable source jump AFTER answer (`L1.3`–`L1.4`).
class ReviewPromptCard extends StatelessWidget {
  const ReviewPromptCard({
    required this.item,
    required this.lexEntry,
    required this.isRevealed,
    this.activeContext,
    this.onJumpToSource,
    super.key,
  });

  final VocabWithSource item;
  final VocabContext? activeContext;
  final LexiconEntry? lexEntry;
  final bool isRevealed;
  final VoidCallback? onJumpToSource;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final entry = item.entry;
    final ctx = activeContext ?? item.primaryContext;
    final sentence = ctx?.sentence ?? entry.sentence;
    final surface = (ctx?.surface.trim().isNotEmpty == true)
        ? ctx!.surface.trim()
        : entry.surface;
    final contextSense = (ctx?.contextSense.trim().isNotEmpty == true)
        ? ctx!.contextSense.trim()
        : entry.contextSense.trim();
    final senseSource = ctx != null && ctx.contextSense.trim().isNotEmpty
        ? ctx.senseSource
        : (entry.contextSense.trim().isNotEmpty
            ? entry.senseSource
            : VocabSenseSource.dictionary);
    final sourceTitle =
        ctx != null ? item.titleForContext(ctx) : item.displaySourceTitle;
    final hasSentence = hasUsableContextSentence(sentence);
    final phonetic = lexEntry?.phonetic ?? '';
    final otherContexts = item.contexts
        .where((c) => ctx == null || c.id != ctx.id)
        .toList(growable: false);

    return LingferSurfaceCard(
      padding: const EdgeInsets.all(LingferTokens.space24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (hasSentence)
            _ClozeOrRevealedSentenceText(
              sentence: sentence,
              surface: surface,
              lemma: entry.lemma,
              isRevealed: isRevealed,
            )
          else
            _buildMeaningFallback(entry.lemma, phonetic, palette),
          if (isRevealed) ...<Widget>[
            const SizedBox(height: LingferTokens.space16),
            Container(height: 1, color: palette.divider),
            const SizedBox(height: LingferTokens.space16),
            Wrap(
              spacing: LingferTokens.space8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Text(
                  surface.isNotEmpty ? surface : entry.lemma,
                  key: const Key('review_revealed_surface_word'),
                  style: TextStyle(
                    fontFamily: LingferTokens.bodySerifFamily,
                    color: palette.brand,
                    fontSize: LingferTokens.fontSizeCardTitle + 1,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (surface.toLowerCase() != entry.lemma.toLowerCase())
                  Text(
                    '（${entry.lemma}）',
                    style: TextStyle(
                      fontFamily: LingferTokens.bodySerifFamily,
                      color: palette.inkSecondary,
                      fontSize: LingferTokens.fontSizeCaption,
                    ),
                  ),
                if (phonetic.isNotEmpty)
                  Text(
                    '/$phonetic/',
                    style: TextStyle(
                      color: palette.inkSecondary,
                      fontSize: LingferTokens.fontSizeCaption,
                    ),
                  ),
                VocabSenseSourcePill(senseSource: senseSource),
              ],
            ),
            const SizedBox(height: LingferTokens.space8),
            Text(
              contextSense.isNotEmpty
                  ? (entry.dictSense.isNotEmpty &&
                          entry.dictSense != contextSense
                      ? '$contextSense\n${entry.dictSense}'
                      : contextSense)
                  : (entry.dictSense.isNotEmpty
                      ? entry.dictSense
                      : (lexEntry?.fullZh ?? LingferStrings.wordNotInDictionary)),
              style: TextStyle(
                color: palette.ink,
                fontSize: LingferTokens.fontSizeBody,
                height: 1.45,
              ),
            ),
            if (otherContexts.isNotEmpty) ...<Widget>[
              const SizedBox(height: LingferTokens.space12),
              Text(
                LingferStrings.reviewOtherContextsLabel,
                style: TextStyle(
                  color: palette.inkSecondary,
                  fontSize: LingferTokens.fontSizeCaption - 1,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              for (final oc in otherContexts.take(2))
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    oc.contextSense.trim().isNotEmpty
                        ? '• ${oc.sentence}（${oc.contextSense.trim()}）'
                        : '• ${oc.sentence}',
                    style: TextStyle(
                      fontFamily: LingferTokens.bodySerifFamily,
                      color: palette.inkSecondary,
                      fontSize: LingferTokens.fontSizeCaption,
                      height: 1.4,
                    ),
                  ),
                ),
            ],
            if (sourceTitle.trim().isNotEmpty) ...<Widget>[
              const SizedBox(height: LingferTokens.space12),
              Align(
                alignment: Alignment.centerLeft,
                child: GestureDetector(
                  key: const Key('review_revealed_source_jump'),
                  behavior: HitTestBehavior.opaque,
                  onTap: onJumpToSource,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: palette.background,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: palette.divider),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          CupertinoIcons.book,
                          size: 14,
                          color: palette.brand,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            '${LingferStrings.reviewFromBook(sourceTitle)} · ${LingferStrings.jumpToSource}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: palette.brand,
                              fontSize: LingferTokens.fontSizeCaption - 1,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 3),
                        Icon(
                          CupertinoIcons.chevron_right,
                          size: 12,
                          color: palette.brand,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
  Widget _buildMeaningFallback(
    String lemma,
    String phonetic,
    LingferPalette palette,
  ) {
    return Column(
      children: <Widget>[
        Text(
          lemma,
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
    );
  }
}

class _ClozeOrRevealedSentenceText extends StatelessWidget {
  const _ClozeOrRevealedSentenceText({
    required this.sentence,
    required this.surface,
    required this.lemma,
    required this.isRevealed,
  });

  final String sentence;
  final String surface;
  final String lemma;
  final bool isRevealed;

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
      height: 1.62,
    );

    if (span == null) {
      return Text(sentence, style: baseStyle);
    }

    final matchedToken = sentence.substring(span.$1, span.$2);
    return RichText(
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
    var borderColor = palette.divider;
    var bgColor = palette.surface;
    var textColor = palette.ink;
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
              width:
                  isRevealed && (choice.isCorrect || isSelected) ? 1.5 : 1.0,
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
