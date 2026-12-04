import 'package:flutter/cupertino.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../lexicon/domain/lexicon_models.dart';

/// Half-height word lookup card displaying dictionary & context senses (`T2.7` & `T3.3`).
class WordLookupSheet extends StatelessWidget {
  const WordLookupSheet({
    required this.contextInfo,
    required this.isAlreadySaved,
    required this.onMarkKnown,
    required this.onSaveVocab,
    this.aiContextSense,
    this.isAiLoading = false,
    this.aiErrorText,
    this.firstEncounterBookTitle,
    this.firstEncounterSentence,
    super.key,
  });

  final TappedWordContext contextInfo;
  final bool isAlreadySaved;
  final VoidCallback onMarkKnown;
  final VoidCallback onSaveVocab;
  final String? aiContextSense;
  final bool isAiLoading;
  final String? aiErrorText;
  final String? firstEncounterBookTitle;
  final String? firstEncounterSentence;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final entry = contextInfo.entry;

    return LingferBottomSheetShell(
      maxHeightFactor: 0.65,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _HeaderRow(contextInfo: contextInfo),
            const SizedBox(height: LingferTokens.space16),
            _ContextSenseSection(
              aiContextSense: aiContextSense,
              isAiLoading: isAiLoading,
              aiErrorText: aiErrorText,
            ),
            const SizedBox(height: LingferTokens.space16),
            Text(
              LingferStrings.dictionarySenseLabel,
              style: TextStyle(
                color: palette.inkSecondary,
                fontSize: LingferTokens.fontSizeCaption,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: LingferTokens.space4),
            Text(
              entry != null && entry.fullZh.isNotEmpty
                  ? entry.fullZh
                  : LingferStrings.wordNotInDictionary,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: palette.ink,
                fontSize: LingferTokens.fontSizeBody,
                height: 1.4,
              ),
            ),
            if (firstEncounterBookTitle != null) ...<Widget>[
              const SizedBox(height: LingferTokens.space16),
              _FirstEncounterBanner(
                bookTitle: firstEncounterBookTitle!,
                sentence: firstEncounterSentence ?? '',
              ),
            ],
            const SizedBox(height: LingferTokens.space16),
            _HighlightedSentenceBlock(
              sentence: contextInfo.sentence,
              targetWord: contextInfo.surface,
            ),
            const SizedBox(height: LingferTokens.space24),
            Row(
              children: <Widget>[
                Expanded(
                  flex: 3,
                  child: LingferPrimaryButton(
                    label: isAlreadySaved
                        ? LingferStrings.alreadyInVocab
                        : LingferStrings.addToVocab,
                    icon: isAlreadySaved
                        ? CupertinoIcons.checkmark_alt
                        : CupertinoIcons.bookmark_fill,
                    onPressed: isAlreadySaved ? null : onSaveVocab,
                  ),
                ),
                const SizedBox(width: LingferTokens.space12),
                Expanded(
                  flex: 2,
                  child: LingferSecondaryButton(
                    label: LingferStrings.markAsKnown,
                    onPressed: onMarkKnown,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderRow extends StatelessWidget {
  const _HeaderRow({required this.contextInfo});

  final TappedWordContext contextInfo;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final entry = contextInfo.entry;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: LingferTokens.space8,
      runSpacing: LingferTokens.space4,
      children: <Widget>[
        Text(
          contextInfo.lemma,
          style: TextStyle(
            fontFamily: LingferTokens.bodySerifFamily,
            color: palette.ink,
            fontSize: LingferTokens.fontSizePageTitle,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (entry != null && entry.phonetic.isNotEmpty)
          Text(
            '/${entry.phonetic}/',
            style: TextStyle(
              color: palette.inkSecondary,
              fontSize: LingferTokens.fontSizeBody,
            ),
          ),
        if (entry != null && entry.level > 0)
          LingferLevelBadge.fromNumericLevel(entry.level),
      ],
    );
  }
}

class _ContextSenseSection extends StatelessWidget {
  const _ContextSenseSection({
    this.aiContextSense,
    this.isAiLoading = false,
    this.aiErrorText,
  });

  final String? aiContextSense;
  final bool isAiLoading;
  final String? aiErrorText;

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
          Text(
            LingferStrings.senseInContextLabel,
            style: TextStyle(
              color: palette.inkSecondary,
              fontSize: LingferTokens.fontSizeCaption,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: LingferTokens.space4),
          if (isAiLoading)
            Container(
              height: LingferTokens.space16,
              width: 160,
              decoration: BoxDecoration(
                color: palette.divider,
                borderRadius: BorderRadius.circular(LingferTokens.space4),
              ),
            )
          else
            Text(
              aiContextSense ??
                  aiErrorText ??
                  LingferStrings.contextSenseUnavailable,
              style: TextStyle(
                color: aiContextSense != null ? palette.ink : palette.inkSecondary,
                fontSize: LingferTokens.fontSizeBody,
                fontWeight: aiContextSense != null
                    ? FontWeight.w600
                    : FontWeight.normal,
              ),
            ),
        ],
      ),
    );
  }
}

class _FirstEncounterBanner extends StatelessWidget {
  const _FirstEncounterBanner({
    required this.bookTitle,
    required this.sentence,
  });

  final String bookTitle;
  final String sentence;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return Container(
      padding: const EdgeInsets.all(LingferTokens.space12),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(LingferTokens.cardRadius),
        border: Border.all(color: palette.revisit),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            LingferStrings.firstEncounteredIn(bookTitle),
            style: TextStyle(
              color: palette.revisit,
              fontSize: LingferTokens.fontSizeCaption,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (sentence.isNotEmpty) ...<Widget>[
            const SizedBox(height: LingferTokens.space4),
            Text(
              sentence,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: LingferTokens.bodySerifFamily,
                color: palette.inkSecondary,
                fontSize: LingferTokens.fontSizeCaption,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _HighlightedSentenceBlock extends StatelessWidget {
  const _HighlightedSentenceBlock({
    required this.sentence,
    required this.targetWord,
  });

  final String sentence;
  final String targetWord;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final lowerSentence = sentence.toLowerCase();
    final lowerTarget = targetWord.toLowerCase();
    final idx = lowerSentence.indexOf(lowerTarget);

    final baseStyle = TextStyle(
      fontFamily: LingferTokens.bodySerifFamily,
      color: palette.inkSecondary,
      fontSize: LingferTokens.fontSizeCaption,
      height: 1.5,
    );

    if (idx < 0 || targetWord.isEmpty) {
      return Text(sentence, style: baseStyle);
    }

    return RichText(
      text: TextSpan(
        style: baseStyle,
        children: <InlineSpan>[
          TextSpan(text: sentence.substring(0, idx)),
          TextSpan(
            text: sentence.substring(idx, idx + targetWord.length),
            style: baseStyle.copyWith(
              color: palette.ink,
              fontWeight: FontWeight.w700,
            ),
          ),
          TextSpan(text: sentence.substring(idx + targetWord.length)),
        ],
      ),
    );
  }
}
