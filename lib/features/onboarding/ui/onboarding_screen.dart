import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../library/data/booklist_repository.dart';
import '../../settings/data/reading_prefs.dart';
import '../domain/onboarding_samples.dart';
import 'onboarding_density_step.dart';

/// Multi-language aware onboarding (`U1` + `T5.1` + `V2.6.2`):
/// Step 0: Reading language -> (if English: Step 1 Goal -> Step 2 Live density -> Step 3 Starter book;
/// if non-English: enters Library directly in 1 tap).
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  int _step = 0;
  bool _isOpeningBook = false;

  Future<void> _selectLanguage(ReadingLanguage lang) async {
    await ref.read(readingPrefsProvider.notifier).setReadingLanguage(lang);
    if (!mounted) return;
    if (lang.isEnglish) {
      setState(() => _step = 1);
      return;
    }
    await ref.read(readingPrefsProvider.notifier).setOnboardingCompleted(true);
    if (mounted) {
      context.go(LingferRoutes.library);
    }
  }

  Future<void> _selectGoal(int index) async {
    setState(() => _step = 2);
    await ref
        .read(readingPrefsProvider.notifier)
        .setUserLevel(onboardingGoalOptions[index].level);
  }

  Future<void> _pickStarterBook(BooklistItem item) async {
    if (_isOpeningBook) return;
    setState(() => _isOpeningBook = true);
    try {
      final bookId = await ref
          .read(booklistRepositoryProvider)
          .addCatalogBookToLibrary(item);
      if (!mounted) return;
      await ref
          .read(readingPrefsProvider.notifier)
          .setOnboardingCompleted(true);
      if (mounted) {
        context.go(LingferRoutes.library);
        context.push(LingferRoutes.readerPath(bookId));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content:Text('这篇暂时打不开，请重试或从书架导入本地文件。')),
        );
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
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: LingferTokens.tabletPageMaxWidth,
            ),
            child: Padding(
              padding: const EdgeInsets.all(LingferTokens.space24),
              child: switch (_step) {
                0 => _Step0LanguageSelection(onSelect: _selectLanguage),
                1 => _Step1GoalSelection(
                    onBack: () => setState(() => _step = 0),
                    onSelect: _selectGoal,
                  ),
                2 => OnboardingDensityStep(
                    onBack: () => setState(() => _step = 1),
                    onNext: () => setState(() => _step = 3),
                  ),
                _ => _Step3StarterBooks(
                    isOpening: _isOpeningBook,
                    onBack: () => setState(() => _step = 2),
                    onSelectBook: _pickStarterBook,
                  ),
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Step0LanguageSelection extends StatelessWidget {
  const _Step0LanguageSelection({required this.onSelect});

  final ValueChanged<ReadingLanguage> onSelect;

  static const List<(ReadingLanguage, String, String)> _items =
      <(ReadingLanguage, String, String)>[
    (
      ReadingLanguage.english,
      LingferStrings.langEnglish,
      LingferStrings.langEnglishDesc,
    ),
    (
      ReadingLanguage.japanese,
      LingferStrings.langJapanese,
      LingferStrings.langJapaneseDesc,
    ),
    (
      ReadingLanguage.european,
      LingferStrings.langEuropean,
      LingferStrings.langEuropeanDesc,
    ),
    (
      ReadingLanguage.chinese,
      LingferStrings.langChinese,
      LingferStrings.langChineseDesc,
    ),
    (
      ReadingLanguage.other,
      LingferStrings.langOther,
      LingferStrings.langOtherDesc,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SizedBox(height: LingferTokens.space16),
        Text(
          LingferStrings.onboardingLangTitle,
          style: TextStyle(
            color: palette.ink,
            fontSize: LingferTokens.fontSizeLargeTitle,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: LingferTokens.space8),
        Text(
          LingferStrings.onboardingLangSubtitle,
          style: TextStyle(
            color: palette.inkSecondary,
            fontSize: LingferTokens.fontSizeBody,
            height: 1.45,
          ),
        ),
        const SizedBox(height: LingferTokens.space24),
        Expanded(
          child: ListView.separated(
            itemCount: _items.length,
            separatorBuilder: (_, _) =>
                const SizedBox(height: LingferTokens.space12),
            itemBuilder: (context, index) {
              final (lang, title, desc) = _items[index];
              return LingferSurfaceCard(
                onTap: () => onSelect(lang),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            title,
                            style: TextStyle(
                              color: palette.ink,
                              fontSize: LingferTokens.fontSizeCardTitle,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: LingferTokens.space4),
                          Text(
                            desc,
                            style: TextStyle(
                              color: palette.inkSecondary,
                              fontSize: LingferTokens.fontSizeCaption,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: LingferTokens.space8),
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

class _Step1GoalSelection extends StatelessWidget {
  const _Step1GoalSelection({
    required this.onBack,
    required this.onSelect,
  });

  final VoidCallback onBack;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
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
            error: (_, _) => CupertinoButton(
              onPressed: () => ref.invalidate(booklistCatalogProvider),
              child: const Text('重新加载短篇'),
            ),
            data: (all) {
              final starters = all.where((b) => b.isBundled && b.chapterCount <= 1).toList();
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
