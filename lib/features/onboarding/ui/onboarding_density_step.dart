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
import 'onboarding_frame.dart';

/// Step 2 of onboarding: live gloss density preview (`低 / 中 / 高`) (`T5.1` & `R2`).
/// Uses the active `readerFontSize` and strictly avoids network requests or
/// persistent vocabulary/profile writes during preview interactions.
class OnboardingDensityStep extends ConsumerStatefulWidget {
  const OnboardingDensityStep({required this.onNext, super.key});

  final VoidCallback onNext;

  @override
  ConsumerState<OnboardingDensityStep> createState() =>
      _OnboardingDensityStepState();
}

class _OnboardingDensityStepState extends ConsumerState<OnboardingDensityStep> {
  final Set<String> _ephemeralSavedLemmas = <String>{};
  final Set<String> _ephemeralKnownLemmas = <String>{};

  void _openOfflinePreviewCard(
    BuildContext context,
    TappedWordContext wordCtx,
  ) {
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
    final prefs = ref.watch(readingPrefsProvider);
    final lexicon =
        ref.watch(lexiconDataSourceProvider).asData?.value ??
        InMemoryLexiconDataSource(
          entries: Map<String, LexiconEntry>.of(onboardingFallbackEntries),
          forms: Map<String, String>.of(onboardingFallbackForms),
        );
    final glosses = selectGlosses(
      paragraph: onboardingPreviewParagraph,
      userLevel: prefs.userLevel,
      density: prefs.glossDensity,
      glossEnabled: true,
      knownLemmas: _ephemeralKnownLemmas,
      vocabLemmas: _ephemeralSavedLemmas,
      lexicon: lexicon,
    );

    final sample = LingferSurfaceCard(
      padding: const EdgeInsets.all(LingferTokens.space16),
      child: GlossedParagraphText(
        paragraphId: 'onboarding-preview',
        text: onboardingPreviewParagraph,
        glosses: glosses,
        fontSize: prefs.readerFontSize,
        lineSpacingDelta: prefs.lineSpacingDelta,
        glossEnabled: true,
        lexicon: lexicon,
        onWordTap: (wordCtx) => _openOfflinePreviewCard(context, wordCtx),
      ),
    );
    return _DensityLayout(
      sample: sample,
      current: prefs.glossDensity,
      onSelect: (value) =>
          ref.read(readingPrefsProvider.notifier).setGlossDensity(value),
      onNext: widget.onNext,
    );
  }
}

class _DensityLayout extends StatelessWidget {
  const _DensityLayout({
    required this.sample,
    required this.current,
    required this.onSelect,
    required this.onNext,
  });
  final Widget sample;
  final GlossDensity current;
  final ValueChanged<GlossDensity> onSelect;
  final VoidCallback onNext;

  Widget _sideBySide(Widget heading, Widget controls) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 5,
          child: SingleChildScrollView(primary: false, child: sample),
        ),
        const SizedBox(width: LingferTokens.space16),
        Expanded(
          flex: 4,
          child: SingleChildScrollView(
            primary: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [heading, controls],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, bounds) {
        final landscape = bounds.maxWidth >= 540 && bounds.maxHeight < 480;
        final large = MediaQuery.textScalerOf(context).scale(16) >= 26;
        final compact = landscape || large || bounds.maxHeight < 420;
        final controls = _DensityControls(
          current: current,
          onSelect: onSelect,
          onNext: onNext,
          compact: compact,
        );
        final heading = compact
            ? Semantics(
                header: true,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: LingferTokens.space12),
                  child: Text(
                    LingferStrings.glossDensitySetting,
                    style: LingferTokens.sheetTitleStyle(
                      LingferAppTheme.paletteOf(context),
                      LingferStrings.glossDensitySetting,
                    ),
                  ),
                ),
              )
            : const OnboardingHeading(
                LingferStrings.onboardingStep2Title,
                LingferStrings.onboardingStep2Subtitle,
              );
        if (landscape) {
          return _sideBySide(heading, controls);
        }
        if (bounds.maxHeight < (large ? 490 : 365)) {
          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                heading,
                sample,
                const SizedBox(height: LingferTokens.space16),
                controls,
              ],
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    heading,
                    sample,
                    const SizedBox(height: LingferTokens.space16),
                  ],
                ),
              ),
            ),
            const SizedBox(height: LingferTokens.space12),
            controls,
          ],
        );
      },
    );
  }
}

class _DensityControls extends StatelessWidget {
  final bool compact;
  const _DensityControls({
    required this.compact,
    required this.current,
    required this.onSelect,
    required this.onNext,
  });
  final GlossDensity current;
  final ValueChanged<GlossDensity> onSelect;
  final VoidCallback onNext;
  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LingferEditorialSegmentedBar<GlossDensity>(
          height: LingferTokens.minTouchTarget,
          value: current,
          items: const [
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
          onChanged: onSelect,
        ),
        const SizedBox(height: LingferTokens.space8),
        Text(
          compact
              ? LingferWelcomeStrings.previewNote
              : LingferStrings.onboardingDensityLiveHint,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: palette.inkSecondary,
            fontSize: LingferTokens.fontSizeCaption,
          ),
        ),
        const SizedBox(height: LingferTokens.space12),
        LingferPrimaryButton(label: LingferStrings.nextStep, onPressed: onNext),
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
