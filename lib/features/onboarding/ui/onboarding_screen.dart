import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../lexicon/data/lexicon_repository.dart';
import '../../lexicon/domain/gloss_selector.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../../library/data/booklist_repository.dart';
import '../../reader/ui/glossed_paragraph_text.dart';
import '../../settings/data/reading_prefs.dart';
import '../domain/onboarding_samples.dart';

/// 3-step onboarding (`U1` & `T5.1`):
/// Step 1: Goal -> Step 2: Live density preview -> Step 3: Starter book (<= 4 taps).
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  int _step = 0;
  int _selectedGoalIdx = 0;
  bool _isOpeningBook = false;

  Future<void> _selectGoal(int index) async {
    setState(() {
      _selectedGoalIdx = index;
      _step = 1;
    });
    await ref
        .read(readingPrefsProvider.notifier)
        .setUserLevel(onboardingGoalOptions[index].level);
  }

  Future<void> _pickStarterBook(BooklistItem item) async {
    if (_isOpeningBook) {
      return;
    }
    setState(() => _isOpeningBook = true);
    try {
      await ref.read(readingPrefsProvider.notifier).setOnboardingCompleted(true);
      final bookId = await ref
          .read(booklistRepositoryProvider)
          .addCatalogBookToLibrary(item);
      if (mounted) {
        context.go(LingferRoutes.library);
        context.push(LingferRoutes.readerPath(bookId));
      }
    } finally {
      if (mounted) {
        setState(() => _isOpeningBook = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);

    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(LingferTokens.space24),
          child: _step == 0
              ? _Step1GoalSelection(
                  selectedIndex: _selectedGoalIdx,
                  onSelect: _selectGoal,
                )
              : _step == 1
                  ? _Step2DensityPreview(
                      onBack: () => setState(() => _step = 0),
                      onNext: () => setState(() => _step = 2),
                    )
                  : _Step3StarterBooks(
                      isOpening: _isOpeningBook,
                      onBack: () => setState(() => _step = 1),
                      onSelectBook: _pickStarterBook,
                    ),
        ),
      ),
    );
  }
}

class _Step1GoalSelection extends StatelessWidget {
  const _Step1GoalSelection({
    required this.selectedIndex,
    required this.onSelect,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SizedBox(height: LingferTokens.space16),
        Text(
          LingferStrings.onboardingStep1Title,
          style: TextStyle(
            color: palette.ink,
            fontSize: LingferTokens.fontSizeLargeTitle,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: LingferTokens.space8),
        Text(
          LingferStrings.onboardingStep1Subtitle,
          style: TextStyle(
            color: palette.inkSecondary,
            fontSize: LingferTokens.fontSizeBody,
          ),
        ),
        const SizedBox(height: LingferTokens.space24),
        Expanded(
          child: ListView.separated(
            itemCount: onboardingGoalOptions.length,
            separatorBuilder: (_, _) =>
                const SizedBox(height: LingferTokens.space12),
            itemBuilder: (context, index) {
              final opt = onboardingGoalOptions[index];
              return LingferSurfaceCard(
                onTap: () => onSelect(index),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Text(
                      opt.label,
                      style: TextStyle(
                        color: palette.ink,
                        fontSize: LingferTokens.fontSizeCardTitle,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Icon(
                      CupertinoIcons.chevron_right,
                      color: palette.inkSecondary,
                      size: LingferTokens.fontSizeBody,
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _Step2DensityPreview extends ConsumerWidget {
  const _Step2DensityPreview({
    required this.onBack,
    required this.onNext,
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

    final glosses = selectGlosses(
      paragraph: onboardingPreviewParagraph,
      userLevel: prefs.userLevel,
      density: prefs.glossDensity,
      glossEnabled: prefs.glossEnabled,
      knownLemmas: const <String>{},
      vocabLemmas: const <String>{},
      lexicon: lexicon,
    );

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
                const SizedBox(height: LingferTokens.space24),
                LingferSurfaceCard(
                  padding: const EdgeInsets.all(LingferTokens.space24),
                  child: GlossedParagraphText(
                    paragraphId: 'onboarding-preview',
                    text: onboardingPreviewParagraph,
                    glosses: glosses,
                    fontSize: LingferTokens.defaultReaderFontSize,
                    glossEnabled: prefs.glossEnabled,
                    lexicon: lexicon,
                  ),
                ),
                const SizedBox(height: LingferTokens.space24),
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
              ],
            ),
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

class _Step3StarterBooks extends ConsumerWidget {
  const _Step3StarterBooks({
    required this.isOpening,
    required this.onBack,
    required this.onSelectBook,
  });

  final bool isOpening;
  final VoidCallback onBack;
  final ValueChanged<BooklistItem> onSelectBook;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = LingferAppTheme.paletteOf(context);
    final catalogAsync = ref.watch(booklistCatalogProvider);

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
        Text(
          LingferStrings.onboardingStep3Title,
          style: TextStyle(
            color: palette.ink,
            fontSize: LingferTokens.fontSizePageTitle,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: LingferTokens.space8),
        Text(
          LingferStrings.onboardingStep3Subtitle,
          style: TextStyle(
            color: palette.inkSecondary,
            fontSize: LingferTokens.fontSizeCaption,
          ),
        ),
        const SizedBox(height: LingferTokens.space24),
        Expanded(
          child: catalogAsync.when(
            loading: () => const Center(child: CupertinoActivityIndicator()),
            error: (_, _) => const SizedBox.shrink(),
            data: (all) {
              final starters = all.where((b) => b.isBundled).toList();
              return ListView.separated(
                itemCount: starters.length,
                separatorBuilder: (_, _) =>
                    const SizedBox(height: LingferTokens.space12),
                itemBuilder: (context, index) {
                  final item = starters[index];
                  return LingferSurfaceCard(
                    onTap: isOpening ? null : () => onSelectBook(item),
                    child: Row(
                      children: <Widget>[
                        SizedBox(
                          width: 60,
                          child: GeneratedBookCover(
                            title: item.title,
                            author: item.author,
                          ),
                        ),
                        const SizedBox(width: LingferTokens.space16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              LingferLevelBadge(
                                label: item.tierLabel,
                                highlighted: true,
                              ),
                              const SizedBox(height: LingferTokens.space8),
                              Text(
                                item.title,
                                style: TextStyle(
                                  fontFamily: LingferTokens.bodySerifFamily,
                                  color: palette.ink,
                                  fontSize: LingferTokens.fontSizeCardTitle,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: LingferTokens.space4),
                              Text(
                                item.summaryZh,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: palette.inkSecondary,
                                  fontSize: LingferTokens.fontSizeCaption,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (isOpening) const CupertinoActivityIndicator(),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
