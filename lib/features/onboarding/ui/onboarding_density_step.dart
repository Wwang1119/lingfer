import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../lexicon/data/lexicon_repository.dart';
import '../../lexicon/domain/gloss_selector.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../../reader/ui/connected_word_lookup_sheet.dart';
import '../../reader/ui/glossed_paragraph_text.dart';
import '../../reader/ui/reader_sheets.dart';
import '../../settings/data/reading_prefs.dart';
import '../domain/onboarding_samples.dart';

/// Step 2 of onboarding: live gloss density preview (`低 / 中 / 高`) (`T5.1`).
class OnboardingDensityStep extends ConsumerWidget {
  const OnboardingDensityStep({
    required this.onBack,
    required this.onNext,
    super.key,
  });

  final VoidCallback onBack;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = LingferAppTheme.paletteOf(context);
    final prefs = ref.watch(readingPrefsProvider);
    final lexicon = ref.watch(lexiconDataSourceProvider).asData?.value ??
        InMemoryLexiconDataSource(
          entries: Map<String, LexiconEntry>.of(onboardingFallbackEntries),
          forms: Map<String, String>.of(onboardingFallbackForms),
        );
    final known = ref.watch(readerKnownLemmasProvider).asData?.value ??
        const <String>{};
    final vocab = ref.watch(readerVocabLemmasProvider).asData?.value ??
        const <String>{};
    final glosses = selectGlosses(
      paragraph: onboardingPreviewParagraph,
      userLevel: prefs.userLevel,
      density: prefs.glossDensity,
      glossEnabled: prefs.glossEnabled,
      knownLemmas: known,
      vocabLemmas: vocab,
      lexicon: lexicon,
    );
    final regularCount =
        glosses.where((g) => g.kind == GlossKind.regular).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Align(
          alignment: Alignment.centerLeft,
          child: CupertinoButton(
            padding: EdgeInsets.zero,
            onPressed: onBack,
            child: Icon(CupertinoIcons.chevron_back, color: palette.ink),
          ),
        ),
        Expanded(
          child: _Step2ScrollableSample(
            prefs: prefs,
            lexicon: lexicon,
            glosses: glosses,
            savedVocabLemmas: vocab,
          ),
        ),
        const SizedBox(height: LingferTokens.space16),
        CupertinoSlidingSegmentedControl<GlossDensity>(
          groupValue: prefs.glossDensity,
          children: const <GlossDensity, Widget>{
            GlossDensity.low: Text(LingferStrings.densityLow),
            GlossDensity.medium: Text(LingferStrings.densityMedium),
            GlossDensity.high: Text(LingferStrings.densityHigh),
          },
          onValueChanged: (d) {
            if (d != null) {
              ref.read(readingPrefsProvider.notifier).setGlossDensity(d);
            }
          },
        ),
        const SizedBox(height: LingferTokens.space8),
        Text(
          LingferStrings.onboardingDensityHint(regularCount),
          textAlign: TextAlign.center,
          style: TextStyle(
            color: palette.inkSecondary,
            fontSize: LingferTokens.fontSizeCaption,
          ),
        ),
        const SizedBox(height: LingferTokens.space16),
        LingferPrimaryButton(
          label: LingferStrings.nextStep,
          onPressed: onNext,
        ),
      ],
    );
  }
}

class _Step2ScrollableSample extends StatelessWidget {
  const _Step2ScrollableSample({
    required this.prefs,
    required this.lexicon,
    required this.glosses,
    required this.savedVocabLemmas,
  });

  final ReadingPrefs prefs;
  final LexiconDataSource lexicon;
  final List<WordGloss> glosses;
  final Set<String> savedVocabLemmas;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return SingleChildScrollView(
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
              fontSize: LingferTokens.defaultReaderFontSize,
              glossEnabled: prefs.glossEnabled,
              lexicon: lexicon,
              onWordTap: (wordCtx) => LingferBottomSheetShell.show<void>(
                context: context,
                builder: (_) => ConnectedWordLookupSheet(
                  bookId: 'onboarding-preview',
                  contextInfo: wordCtx,
                  initiallySaved: savedVocabLemmas.contains(wordCtx.lemma),
                  onMarkedKnown: () {},
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
