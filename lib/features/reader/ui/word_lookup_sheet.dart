import 'package:flutter/cupertino.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../lexicon/domain/lexicon_models.dart';

/// Half-height word lookup card displaying contextual sense + note first,
/// collapsible dictionary entry below, and revisit banner (`T2.7`, `T3.3`, & `Phase C2`).
class WordLookupSheet extends StatefulWidget {
  const WordLookupSheet({
    required this.contextInfo,
    required this.isAlreadySaved,
    required this.onMarkKnown,
    required this.onSaveVocab,
    this.aiContextSense,
    this.aiContextNote,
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
  final String? aiContextNote;
  final bool isAiLoading;
  final String? aiErrorText;
  final String? firstEncounterBookTitle;
  final String? firstEncounterSentence;

  @override
  State<WordLookupSheet> createState() => _WordLookupSheetState();
}

class _WordLookupSheetState extends State<WordLookupSheet> {
  bool? _dictExpandedOverride;

  bool get _isDictExpanded =>
      _dictExpandedOverride ??
      (widget.aiContextSense == null || widget.aiContextSense!.isEmpty);

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final entry = widget.contextInfo.entry;

    return LingferBottomSheetShell(
      maxHeightFactor: 0.68,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _HeaderRow(contextInfo: widget.contextInfo),
            const SizedBox(height: LingferTokens.space16),
            _ContextSenseSection(
              aiContextSense: widget.aiContextSense,
              aiContextNote: widget.aiContextNote,
              isAiLoading: widget.isAiLoading,
              aiErrorText: widget.aiErrorText,
            ),
            const SizedBox(height: LingferTokens.space12),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () =>
                  setState(() => _dictExpandedOverride = !_isDictExpanded),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(vertical: LingferTokens.space4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Text(
                      _isDictExpanded
                          ? LingferStrings.dictionarySenseLabel
                          : LingferStrings.expandDictSense,
                      style: TextStyle(
                        color: palette.inkSecondary,
                        fontSize: LingferTokens.fontSizeCaption,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Icon(
                      _isDictExpanded
                          ? CupertinoIcons.chevron_up
                          : CupertinoIcons.chevron_down,
                      size: 14,
                      color: palette.inkSecondary,
                    ),
                  ],
                ),
              ),
            ),
            if (_isDictExpanded) ...<Widget>[
              const SizedBox(height: LingferTokens.space4),
              Text(
                entry != null && entry.fullZh.isNotEmpty
                    ? entry.fullZh
                    : LingferStrings.wordNotInDictionary,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: palette.ink,
                  fontSize: LingferTokens.fontSizeBody,
                  height: 1.4,
                ),
              ),
            ],
            if (widget.firstEncounterBookTitle != null) ...<Widget>[
              const SizedBox(height: LingferTokens.space16),
              _FirstEncounterBanner(
                bookTitle: widget.firstEncounterBookTitle!,
                sentence: widget.firstEncounterSentence ?? '',
              ),
            ],
            const SizedBox(height: LingferTokens.space16),
            _HighlightedSentenceBlock(
              sentence: widget.contextInfo.sentence,
              targetWord: widget.contextInfo.surface,
            ),
            const SizedBox(height: LingferTokens.space24),
            Row(
              children: <Widget>[
                Expanded(
                  flex: 3,
                  child: LingferPrimaryButton(
                    label: widget.isAlreadySaved
                        ? LingferStrings.alreadyInVocab
                        : LingferStrings.addToVocab,
                    icon: widget.isAlreadySaved
                        ? CupertinoIcons.checkmark_alt
                        : CupertinoIcons.bookmark_fill,
                    onPressed: widget.isAlreadySaved ? null : widget.onSaveVocab,
                  ),
                ),
                const SizedBox(width: LingferTokens.space12),
                Expanded(
                  flex: 2,
                  child: LingferSecondaryButton(
                    label: LingferStrings.markAsKnown,
                    onPressed: widget.onMarkKnown,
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
    this.aiContextNote,
    this.isAiLoading = false,
    this.aiErrorText,
  });

  final String? aiContextSense;
  final String? aiContextNote;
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
          const SizedBox(height: LingferTokens.space8),
          if (aiContextSense != null && aiContextSense!.isNotEmpty) ...<Widget>[
            Text(
              aiContextSense!,
              style: TextStyle(
                color: palette.ink,
                fontSize: LingferTokens.fontSizeBody,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (aiContextNote != null && aiContextNote!.isNotEmpty) ...<Widget>[
              const SizedBox(height: LingferTokens.space4),
              Text(
                aiContextNote!,
                style: TextStyle(
                  color: palette.inkSecondary,
                  fontSize: LingferTokens.fontSizeCaption,
                ),
              ),
            ],
          ] else if (isAiLoading)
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
              aiErrorText ?? LingferStrings.contextSenseUnavailable,
              style: TextStyle(
                color: palette.inkSecondary,
                fontSize: LingferTokens.fontSizeCaption,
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
    if (sentence.isEmpty) {
      return const SizedBox.shrink();
    }

    final lowerSentence = sentence.toLowerCase();
    final lowerWord = targetWord.toLowerCase();
    final matchIdx = lowerSentence.indexOf(lowerWord);
    final baseStyle = TextStyle(
      fontFamily: LingferTokens.bodySerifFamily,
      color: palette.inkSecondary,
      fontSize: LingferTokens.fontSizeCaption,
      height: 1.5,
    );

    if (matchIdx < 0) {
      return Text(sentence, style: baseStyle);
    }

    final endIdx = matchIdx + targetWord.length;
    return RichText(
      text: TextSpan(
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
    );
  }
}
