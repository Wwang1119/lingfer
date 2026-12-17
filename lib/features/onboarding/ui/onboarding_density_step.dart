import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../lexicon/data/lexicon_repository.dart';
import '../../lexicon/domain/gloss_selector.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../../reader/domain/reading_mode.dart';
import '../../reader/ui/glossed_paragraph_text.dart';
import '../../reader/ui/word_lookup_sheet.dart';
import '../../settings/data/reading_prefs.dart';
import '../domain/onboarding_samples.dart';

/// Step 2 of onboarding: live gloss density preview (`低 / 中 / 高`) (`T5.1` & `R2`).
/// Uses the active `readerFontSize` and strictly avoids network requests or
/// persistent vocabulary/profile writes during preview interactions.
class OnboardingDensityStep extends ConsumerStatefulWidget {
  const OnboardingDensityStep({
    required this.onBack,
    required this.onNext,
    super.key,
  });

  final VoidCallback onBack;
  final VoidCallback onNext;

  @override
  ConsumerState<OnboardingDensityStep> createState() =>
      _OnboardingDensityStepState();
}

class _OnboardingDensityStepState extends ConsumerState<OnboardingDensityStep> {
  final Set<String> _ephemeralSavedLemmas = <String>{};
  final Set<String> _ephemeralKnownLemmas = <String>{};

  void _openOfflinePreviewCard(BuildContext context, TappedWordContext wordCtx) {
    LingferBottomSheetShell.show<void>(
      context: context,
      builder: (_) => _OfflineOnboardingLookupSheet(
        wordCtx: wordCtx,
        initiallySaved: _ephemeralSavedLemmas.contains(wordCtx.lemma),
        onEphemeralSave: () {
          if (mounted) {
            setState(() => _ephemeralSavedLemmas.add(wordCtx.lemma));
          }
        },
        onEphemeralMarkKnown: () {
          if (mounted) {
            setState(() => _ephemeralKnownLemmas.add(wordCtx.lemma));
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final prefs = ref.watch(readingPrefsProvider);
    final lexicon = ref.watch(lexiconDataSourceProvider).asData?.value ??
        InMemoryLexiconDataSource(
          entries: Map<String, LexiconEntry>.of(onboardingFallbackEntries),
          forms: Map<String, String>.of(onboardingFallbackForms),
        );
    final glosses = selectGlosses(
      paragraph: onboardingPreviewParagraph,
      userLevel: prefs.userLevel,
      density: prefs.glossDensity,
      glossEnabled: prefs.glossEnabled,
      knownLemmas: _ephemeralKnownLemmas,
      vocabLemmas: _ephemeralSavedLemmas,
      lexicon: lexicon,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Align(
          alignment: Alignment.centerLeft,
          child: CupertinoButton(
            padding: EdgeInsets.zero,
            onPressed: widget.onBack,
            child: Icon(CupertinoIcons.chevron_back, color: palette.ink),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  LingferStrings.onboardingStep2Title,
                  style: TextStyle(
                    color: palette.ink,
                    fontSize: LingferTokens.fontSizePageTitle,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: LingferTokens.space8),
                Text(
                  LingferStrings.onboardingStep2Subtitle,
                  style: TextStyle(
                    color: palette.inkSecondary,
                    fontSize: LingferTokens.fontSizeCaption,
                  ),
                ),
                const SizedBox(height: LingferTokens.space16),
                LingferSurfaceCard(
                  padding: const EdgeInsets.all(LingferTokens.space24),
                  child: GlossedParagraphText(
                    paragraphId: 'onboarding-preview',
                    text: onboardingPreviewParagraph,
                    glosses: glosses,
                    fontSize: prefs.readerFontSize,
                    glossEnabled: prefs.glossEnabled,
                    lexicon: lexicon,
                    onWordTap: (wordCtx) =>
                        _openOfflinePreviewCard(context, wordCtx),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: LingferTokens.space16),
        LingferEditorialSegmentedBar<GlossDensity>(
          value: prefs.glossDensity,
          items: const <EditorialSegmentItem<GlossDensity>>[
            EditorialSegmentItem(
              value: GlossDensity.low,
              label: LingferStrings.densityLow,
            ),
            EditorialSegmentItem(
              value: GlossDensity.medium,
              label: LingferStrings.densityMedium,
            ),
            EditorialSegmentItem(
              value: GlossDensity.high,
              label: LingferStrings.densityHigh,
            ),
          ],
          onChanged: (d) =>
              ref.read(readingPrefsProvider.notifier).setGlossDensity(d),
        ),
        const SizedBox(height: LingferTokens.space8),
        Text(
          LingferStrings.onboardingDensityLiveHint,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: palette.inkSecondary,
            fontSize: LingferTokens.fontSizeCaption,
          ),
        ),
        const SizedBox(height: LingferTokens.space16),
        LingferPrimaryButton(
          label: LingferStrings.nextStep,
          onPressed: widget.onNext,
        ),
      ],
    );
  }
}

class _OfflineOnboardingLookupSheet extends ConsumerStatefulWidget {
  const _OfflineOnboardingLookupSheet({
    required this.wordCtx,
    required this.initiallySaved,
    required this.onEphemeralSave,
    required this.onEphemeralMarkKnown,
  });

  final TappedWordContext wordCtx;
  final bool initiallySaved;
  final VoidCallback onEphemeralSave;
  final VoidCallback onEphemeralMarkKnown;

  @override
  ConsumerState<_OfflineOnboardingLookupSheet> createState() =>
      _OfflineOnboardingLookupSheetState();
}

class _OfflineOnboardingLookupSheetState
    extends ConsumerState<_OfflineOnboardingLookupSheet> {
  late bool _saved;

  @override
  void initState() {
    super.initState();
    _saved = widget.initiallySaved;
  }

  @override
  Widget build(BuildContext context) {
    final fontSize = ref.watch(
      readingPrefsProvider.select((p) => p.readerFontSize),
    );
    return WordLookupSheet(
      contextInfo: widget.wordCtx,
      isAlreadySaved: _saved,
      readingMode: ReadingMode.study,
      typography: ReaderTypographyScale.fromFontSize(fontSize),
      onFontSizeChanged: (next) =>
          ref.read(readingPrefsProvider.notifier).setReaderFontSize(next),
      onSaveVocab: () {
        setState(() => _saved = true);
        widget.onEphemeralSave();
      },
      onMarkKnown: () {
        widget.onEphemeralMarkKnown();
        Navigator.of(context).maybePop();
      },
    );
  }
}
