import 'package:flutter/cupertino.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../../settings/data/reading_prefs.dart';
import 'word_lookup_actions.dart';

class WordLookupHeaderRow extends StatelessWidget {
  const WordLookupHeaderRow({
    required this.contextInfo,
    required this.typography,
    required this.collapseToAa,
    required this.compactFontBarOpen,
    required this.onToggleCompactFontBar,
    required this.onFontSizeChanged,
    required this.onClose,
    super.key,
  });

  final TappedWordContext contextInfo;
  final ReaderTypographyScale typography;
  final bool collapseToAa;
  final bool compactFontBarOpen;
  final VoidCallback onToggleCompactFontBar;
  final ValueChanged<double>? onFontSizeChanged;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final entry = contextInfo.entry;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: LingferTokens.space8,
            runSpacing: LingferTokens.space4,
            children: <Widget>[
              Text(
                contextInfo.lemma,
                key: const Key('word_lookup_lemma_title'),
                style: TextStyle(
                  fontFamily: LingferTokens.bodySerifFamily,
                  color: palette.ink,
                  fontSize: typography.lemmaTitleFontSize,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (entry != null && entry.phonetic.isNotEmpty)
                Text(
                  '/${entry.phonetic}/',
                  style: TextStyle(
                    color: palette.inkSecondary,
                    fontSize: typography.phoneticFontSize,
                  ),
                ),
              if (entry != null && entry.level > 0)
                LingferLevelBadge.fromNumericLevel(entry.level),
            ],
          ),
        ),
        const SizedBox(width: LingferTokens.space8),
        if (onFontSizeChanged != null) ...<Widget>[
          if (collapseToAa)
            WordLookupCompactAaButton(
              expanded: compactFontBarOpen,
              onTap: onToggleCompactFontBar,
            )
          else
            WordLookupFontStepper(
              typography: typography,
              onFontSizeChanged: onFontSizeChanged!,
            ),
          const SizedBox(width: LingferTokens.space8),
        ],
        WordLookupCloseButton(onClose: onClose),
      ],
    );
  }
}

class WordLookupInlineCompactFontBar extends StatelessWidget {
  const WordLookupInlineCompactFontBar({
    required this.typography,
    required this.onFontSizeChanged,
    super.key,
  });

  final ReaderTypographyScale typography;
  final ValueChanged<double> onFontSizeChanged;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return Container(
      key: const Key('word_lookup_inline_font_bar'),
      padding: const EdgeInsets.symmetric(
        horizontal: LingferTokens.space12,
        vertical: LingferTokens.space8,
      ),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(LingferTokens.space12),
        border: Border.all(color: palette.divider),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Flexible(
            child: Text(
              '${LingferStrings.fontSizeLabel} · ${typography.bodyFontSize.toInt()}',
              style: TextStyle(
                color: palette.inkSecondary,
                fontSize: LingferTokens.fontSizeCaption,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          WordLookupFontStepper(
            typography: typography,
            onFontSizeChanged: onFontSizeChanged,
          ),
        ],
      ),
    );
  }
}

class WordLookupContextSenseSection extends StatelessWidget {
  const WordLookupContextSenseSection({
    required this.typography,
    this.aiContextSense,
    this.aiContextNote,
    this.isAiLoading = false,
    this.aiErrorText,
    this.onRetryAi,
    this.onCollapse,
    this.aiActionLabel = LingferStrings.retry,
    super.key,
  });

  final ReaderTypographyScale typography;
  final String? aiContextSense, aiContextNote, aiErrorText;
  final bool isAiLoading;
  final VoidCallback? onRetryAi, onCollapse;
  final String aiActionLabel;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return Container(
      padding: const EdgeInsets.all(LingferTokens.space12),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(LingferTokens.cardRadius),
        border: Border.all(color: palette.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onCollapse,
            child: Row(
              children: <Widget>[
                Text(
                  LingferStrings.senseInContextLabel,
                  style: TextStyle(
                    color: palette.inkSecondary,
                    fontSize: LingferTokens.fontSizeCaption,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (aiContextSense != null &&
                    aiContextSense!.isNotEmpty) ...<Widget>[
                  const SizedBox(width: LingferTokens.space8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: palette.surface,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: palette.divider),
                    ),
                    child: Text(
                      LingferStrings.senseSourceAi,
                      style: TextStyle(
                        color: palette.inkSecondary,
                        fontSize: LingferTokens.fontSizeCaption - 2,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                if (onCollapse != null) ...<Widget>[
                  const Spacer(),
                  Icon(
                    CupertinoIcons.chevron_up,
                    size: 14,
                    color: palette.inkSecondary,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: LingferTokens.space8),
          if (aiContextSense != null && aiContextSense!.isNotEmpty) ...<Widget>[
            Text(
              aiContextSense!,
              key: const Key('word_lookup_context_sense'),
              style: TextStyle(
                color: palette.ink,
                fontSize: typography.primarySenseFontSize,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
            if (aiContextNote != null && aiContextNote!.isNotEmpty) ...<Widget>[
              const SizedBox(height: LingferTokens.space4),
              Text(
                aiContextNote!,
                key: const Key('word_lookup_context_note'),
                style: TextStyle(
                  color: palette.inkSecondary,
                  fontSize: typography.secondarySenseFontSize,
                  height: 1.45,
                ),
              ),
            ],
          ] else if (isAiLoading)
            Container(
              key: const Key('word_lookup_ai_loading'),
              height: LingferTokens.space16,
              width: 160,
              decoration: BoxDecoration(
                color: palette.divider,
                borderRadius: BorderRadius.circular(LingferTokens.space4),
              ),
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                Expanded(
                  child: Text(
                    aiErrorText ?? LingferStrings.contextSenseUnavailable,
                    key: const Key('word_lookup_context_fallback'),
                    style: TextStyle(
                      color: palette.inkSecondary,
                      fontSize: typography.secondarySenseFontSize,
                      height: 1.45,
                    ),
                  ),
                ),
                if (onRetryAi != null) ...<Widget>[
                  const SizedBox(width: LingferTokens.space8),
                  GestureDetector(
                    key: const Key('word_lookup_ai_retry'),
                    behavior: HitTestBehavior.opaque,
                    onTap: onRetryAi,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: palette.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: palette.divider),
                      ),
                      child: Text(
                        aiActionLabel,
                        style: TextStyle(
                          color: palette.brand,
                          fontSize: LingferTokens.fontSizeCaption,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

class WordLookupFirstEncounterBanner extends StatelessWidget {
  const WordLookupFirstEncounterBanner({
    required this.bookTitle,
    required this.sentence,
    required this.typography,
    super.key,
  });

  final String bookTitle;
  final String sentence;
  final ReaderTypographyScale typography;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return Container(
      padding: const EdgeInsets.all(LingferTokens.space12),
      decoration: BoxDecoration(
        color: palette.highlight,
        borderRadius: BorderRadius.circular(LingferTokens.cardRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            LingferStrings.firstEncounteredIn(bookTitle),
            style: TextStyle(
              color: palette.ink,
              fontSize: LingferTokens.fontSizeCaption,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (sentence.isNotEmpty) ...<Widget>[
            const SizedBox(height: LingferTokens.space4),
            Text(
              sentence,
              style: TextStyle(
                fontFamily: LingferTokens.bodySerifFamily,
                color: palette.inkSecondary,
                fontSize: typography.secondarySenseFontSize,
                height: 1.45,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class WordLookupHighlightedSentenceBlock extends StatelessWidget {
  const WordLookupHighlightedSentenceBlock({
    required this.sentence,
    required this.targetWord,
    required this.typography,
    super.key,
  });

  final String sentence;
  final String targetWord;
  final ReaderTypographyScale typography;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    if (sentence.isEmpty) {
      return const SizedBox.shrink();
    }

    final lowerSentence = sentence.toLowerCase();
    final lowerWord = targetWord.toLowerCase();
    final matchIdx = lowerSentence.indexOf(lowerWord);
    final baseStyle = TextStyle(
      fontFamily: LingferTokens.bodySerifFamily,
      color: palette.inkSecondary,
      fontSize: typography.secondarySenseFontSize,
      height: 1.5,
    );

    if (matchIdx < 0) {
      return Text(
        sentence,
        key: const Key('word_lookup_sentence_text'),
        style: baseStyle,
      );
    }

    final endIdx = matchIdx + targetWord.length;
    return Text.rich(
      TextSpan(
        style: baseStyle,
        children: <InlineSpan>[
          if (matchIdx > 0) TextSpan(text: sentence.substring(0, matchIdx)),
          TextSpan(
            text: sentence.substring(matchIdx, endIdx),
            style: baseStyle.copyWith(
              color: palette.ink,
              fontWeight: FontWeight.bold,
            ),
          ),
          if (endIdx < sentence.length)
            TextSpan(text: sentence.substring(endIdx)),
        ],
      ),
      key: const Key('word_lookup_sentence_text'),
      style: baseStyle,
    );
  }
}
