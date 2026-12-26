import 'package:flutter/cupertino.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../../settings/data/reading_prefs.dart';
import '../domain/reading_mode.dart';
import 'word_lookup_actions.dart';
import 'word_lookup_sections.dart';

/// Mode-adaptive word lookup card (`Section 1.2`, `2.1`–`2.2`, & `R1`):
/// - `study`: Dictionary core meaning first, contextual sense collapsed until tapped, primary CTA = Save Vocab.
/// - `reading` / `parallel`: Contextual sense first, primary CTA = Translate Paragraph (when provided).
/// - `R1`: Live `A− / A＋` (or compact `Aa` when tight) synced to shared [ReaderTypographyScale].
class WordLookupSheet extends StatefulWidget {
  const WordLookupSheet({
    required this.contextInfo,
    required this.isAlreadySaved,
    required this.onMarkKnown,
    required this.onSaveVocab,
    this.saving = false,
    this.storageMessage,
    this.onReload,
    this.isKnownWord = false,
    this.isMasteredVocab = false,
    this.onUndoKnown,
    this.archiveReasonText,
    this.canAddAdditionalContext = false,
    this.readingMode = ReadingMode.reading,
    this.typography,
    this.onFontSizeChanged,
    this.onClose,
    this.onTranslateParagraph,
    this.aiContextSense,
    this.aiContextNote,
    this.isAiLoading = false,
    this.aiErrorText,
    this.onRetryAi,
    this.aiActionLabel = LingferStrings.retry,
    this.initiallyExpandStudyContext = false,
    this.firstEncounterBookTitle,
    this.firstEncounterSentence,
    super.key,
  });

  final TappedWordContext contextInfo;
  final bool isAlreadySaved;
  final bool saving;
  final String? storageMessage;
  final VoidCallback? onReload;
  final bool isKnownWord;
  final bool isMasteredVocab;
  final bool canAddAdditionalContext;
  final VoidCallback onMarkKnown;
  final VoidCallback? onUndoKnown;
  final VoidCallback onSaveVocab;
  final String? archiveReasonText;
  final ReadingMode readingMode;
  final ReaderTypographyScale? typography;
  final ValueChanged<double>? onFontSizeChanged;
  final VoidCallback? onClose;
  final VoidCallback? onTranslateParagraph;
  final String? aiContextSense;
  final String? aiContextNote;
  final bool isAiLoading;
  final String? aiErrorText;
  final VoidCallback? onRetryAi;
  final String aiActionLabel;
  final bool initiallyExpandStudyContext;
  final String? firstEncounterBookTitle;
  final String? firstEncounterSentence;

  @override
  State<WordLookupSheet> createState() => _WordLookupSheetState();
}

class _WordLookupSheetState extends State<WordLookupSheet> {
  bool? _dictExpandedOverride;
  late bool _studyContextExpanded;
  bool _compactFontBarOpen = false;

  @override
  void initState() {
    super.initState();
    _studyContextExpanded = widget.initiallyExpandStudyContext;
  }

  bool get _isDictExpanded =>
      _dictExpandedOverride ??
      (widget.readingMode.dictionaryFirstInLookup ||
          widget.aiContextSense == null ||
          widget.aiContextSense!.isEmpty);

  ReaderTypographyScale get _scale =>
      widget.typography ??
      ReaderTypographyScale.fromFontSize(LingferTokens.defaultReaderFontSize);

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final isLandscape = size.width > size.height;
    final scale = _scale;
    final handleClose =
        widget.onClose ?? () => Navigator.of(context).maybePop();

    return LingferBottomSheetShell(
      maxHeightFactor: isLandscape ? 0.88 : 0.76,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final collapseToAa = _shouldCollapseStepperToAa(
            context: context,
            maxWidth: constraints.maxWidth,
            scale: scale,
          );
          final showFontBar =
              widget.onFontSizeChanged != null &&
              collapseToAa &&
              _compactFontBarOpen;

          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                WordLookupHeaderRow(
                  contextInfo: widget.contextInfo,
                  typography: scale,
                  collapseToAa: collapseToAa,
                  compactFontBarOpen: _compactFontBarOpen,
                  onToggleCompactFontBar: () => setState(
                    () => _compactFontBarOpen = !_compactFontBarOpen,
                  ),
                  onFontSizeChanged: widget.onFontSizeChanged,
                  onClose: handleClose,
                ),
                if (showFontBar) ...<Widget>[
                  const SizedBox(height: LingferTokens.space12),
                  WordLookupInlineCompactFontBar(
                    typography: scale,
                    onFontSizeChanged: widget.onFontSizeChanged!,
                  ),
                ],
                const SizedBox(height: LingferTokens.space16),
                ..._buildSenseBody(context, scale),
                ..._learning(context, scale),
              ],
            ),
          );
        },
      ),
    );
  }

  List<Widget> _learning(BuildContext context, ReaderTypographyScale scale) {
    final palette = LingferAppTheme.paletteOf(context);
    return [
      if (widget.firstEncounterBookTitle != null) ...<Widget>[
        const SizedBox(height: LingferTokens.space16),
        WordLookupFirstEncounterBanner(
          bookTitle: widget.firstEncounterBookTitle!,
          sentence: widget.firstEncounterSentence ?? '',
          typography: scale,
        ),
      ],
      if (widget.archiveReasonText != null &&
          widget.archiveReasonText!.trim().isNotEmpty) ...<Widget>[
        const SizedBox(height: LingferTokens.space12),
        Container(
          key: const Key('word_lookup_archive_reason'),
          padding: const EdgeInsets.symmetric(
            horizontal: LingferTokens.space12,
            vertical: LingferTokens.space8,
          ),
          decoration: BoxDecoration(
            color: palette.background,
            borderRadius: BorderRadius.circular(LingferTokens.space12),
            border: Border.all(color: palette.divider),
          ),
          child: Text(
            widget.archiveReasonText!,
            style: TextStyle(
              color: palette.inkSecondary,
              fontSize: LingferTokens.fontSizeCaption - 0.5,
              height: 1.42,
            ),
          ),
        ),
      ],
      const SizedBox(height: LingferTokens.space16),
      WordLookupHighlightedSentenceBlock(
        sentence: widget.contextInfo.sentence,
        targetWord: widget.contextInfo.surface,
        typography: scale,
      ),
      const SizedBox(height: LingferTokens.space24),
      if (widget.storageMessage != null)
        Padding(
          padding: const EdgeInsets.only(bottom: LingferTokens.space12),
          child: Semantics(
            liveRegion: true,
            child: Text(
              widget.storageMessage!,
              key: const Key('lookup_storage_status'),
              style: TextStyle(
                color: palette.danger,
                height: 1.4,
                fontSize: LingferTokens.fontSizeCaption,
              ),
            ),
          ),
        ),
      LookupActionButtons(
        saving: widget.saving,
        onReload: widget.onReload,
        dictFirst: widget.readingMode.dictionaryFirstInLookup,
        isAlreadySaved: widget.isAlreadySaved,
        isKnownWord: widget.isKnownWord,
        isMasteredVocab: widget.isMasteredVocab,
        canAddAdditionalContext: widget.canAddAdditionalContext,
        onSaveVocab: widget.onSaveVocab,
        onMarkKnown: widget.onMarkKnown,
        onUndoKnown: widget.onUndoKnown,
        onTranslateParagraph: widget.onTranslateParagraph,
      ),
    ];
  }

  List<Widget> _buildSenseBody(
    BuildContext context,
    ReaderTypographyScale scale,
  ) {
    final palette = LingferAppTheme.paletteOf(context);
    final entry = widget.contextInfo.entry;
    final dictText = entry != null && entry.fullZh.isNotEmpty
        ? entry.fullZh
        : LingferStrings.wordNotInDictionary;
    final dictWidget = Text(
      dictText,
      key: const Key('word_lookup_dict_text'),
      style: TextStyle(
        color: palette.ink,
        fontSize: scale.primarySenseFontSize,
        height: 1.45,
      ),
    );
    WordLookupContextSenseSection buildContextCard({
      VoidCallback? onCollapse,
    }) => WordLookupContextSenseSection(
      typography: scale,
      aiContextSense: widget.aiContextSense,
      aiContextNote: widget.aiContextNote,
      isAiLoading: widget.isAiLoading,
      aiErrorText: widget.aiErrorText,
      onRetryAi: widget.onRetryAi,
      aiActionLabel: widget.aiActionLabel,
      onCollapse: onCollapse,
    );

    if (widget.readingMode.dictionaryFirstInLookup) {
      return <Widget>[
        Text(
          LingferStrings.dictionarySenseLabel,
          style: TextStyle(
            color: palette.inkSecondary,
            fontSize: LingferTokens.fontSizeCaption,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: LingferTokens.space4),
        dictWidget,
        const SizedBox(height: LingferTokens.space12),
        if (_studyContextExpanded)
          buildContextCard(
            onCollapse: () => setState(() => _studyContextExpanded = false),
          )
        else
          LookupCollapsibleToggleRow(
            label: LingferStrings.senseInContextLabel,
            expanded: false,
            onTap: () => setState(() => _studyContextExpanded = true),
          ),
      ];
    }

    return <Widget>[
      buildContextCard(),
      const SizedBox(height: LingferTokens.space12),
      LookupCollapsibleToggleRow(
        label: _isDictExpanded
            ? LingferStrings.dictionarySenseLabel
            : LingferStrings.expandDictSense,
        expanded: _isDictExpanded,
        onTap: () => setState(() => _dictExpandedOverride = !_isDictExpanded),
      ),
      if (_isDictExpanded) ...<Widget>[
        const SizedBox(height: LingferTokens.space4),
        dictWidget,
      ],
    ];
  }

  bool _shouldCollapseStepperToAa({
    required BuildContext context,
    required double maxWidth,
    required ReaderTypographyScale scale,
  }) {
    if (widget.onFontSizeChanged == null) return false;
    final textScaler = MediaQuery.textScalerOf(context);
    if (maxWidth < 292 || textScaler.scale(1.0) >= 1.32) {
      return true;
    }
    final tp = TextPainter(
      text: TextSpan(
        text: widget.contextInfo.lemma,
        style: TextStyle(
          fontFamily: LingferTokens.bodySerifFamily,
          fontSize: scale.lemmaTitleFontSize,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
      maxLines: 1,
    )..layout();
    final lemmaWidth = tp.width;
    tp.dispose();
    return lemmaWidth + 132.0 > maxWidth;
  }
}
