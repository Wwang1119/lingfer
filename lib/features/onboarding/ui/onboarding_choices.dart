import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../library/data/booklist_repository.dart';
import '../../settings/data/reading_prefs.dart';
import '../domain/onboarding_samples.dart';
import 'onboarding_frame.dart';

class OnboardingLanguages extends StatelessWidget {
  const OnboardingLanguages({required this.onSelect, super.key});
  final ValueChanged<ReadingLanguage> onSelect;
  static const _options = [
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
    return _ChoiceList(
      heading: const OnboardingHeading(
        LingferStrings.onboardingLangTitle,
        LingferStrings.onboardingLangSubtitle,
      ),
      cards: [
        for (final (language, title, hint) in _options)
          _ChoiceCard(
            title: title,
            description: hint,
            onTap: () => onSelect(language),
          ),
      ],
    );
  }
}

class OnboardingGoals extends StatelessWidget {
  const OnboardingGoals({required this.onSelect, super.key});
  final ValueChanged<int> onSelect;
  @override
  Widget build(BuildContext context) {
    return _ChoiceList(
      heading: const OnboardingHeading(
        LingferStrings.onboardingStep1Title,
        LingferStrings.onboardingStep1Subtitle,
      ),
      cards: [
        for (final (index, option) in onboardingGoalOptions.indexed)
          _ChoiceCard(title: option.label, onTap: () => onSelect(index)),
      ],
    );
  }
}

class _ChoiceList extends StatelessWidget {
  const _ChoiceList({required this.heading, required this.cards});
  final OnboardingHeading heading;
  final List<Widget> cards;
  @override
  Widget build(BuildContext context) {
    // The heading also scrolls, so a large system type size never leaves a
    // sliver of viewport for the choices. These lists are short and bounded.
    return SingleChildScrollView(
      key: ValueKey(heading.title),
      padding: const EdgeInsets.only(bottom: LingferTokens.space24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          heading,
          for (final card in cards) ...[
            card,
            const SizedBox(height: LingferTokens.space12),
          ],
        ],
      ),
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    required this.title,
    required this.onTap,
    this.description,
  });
  final String title;
  final String? description;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return Semantics(
      button: true,
      child: LingferSurfaceCard(
        onTap: onTap,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: palette.ink,
                      fontSize: LingferTokens.fontSizeCardTitle,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (description != null) ...[
                    const SizedBox(height: LingferTokens.space4),
                    Text(
                      description!,
                      style: TextStyle(
                        color: palette.inkSecondary,
                        fontSize: LingferTokens.fontSizeCaption,
                        height: 1.4,
                      ),
                    ),
                  ],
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
      ),
    );
  }
}

class OnboardingStarters extends ConsumerWidget {
  const OnboardingStarters({
    required this.opening,
    required this.onChoose,
    super.key,
  });
  final String? opening;
  final ValueChanged<BooklistItem> onChoose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _ChoiceList(
      heading: const OnboardingHeading(
        LingferStrings.onboardingStep3Title,
        LingferStrings.onboardingStep3Subtitle,
      ),
      cards: ref
          .watch(booklistCatalogProvider)
          .when(
            loading: () => const [Center(child: CupertinoActivityIndicator())],
            error: (_, _) => [
              CupertinoButton(
                onPressed: () => ref.invalidate(booklistCatalogProvider),
                child: const Text(LingferWelcomeStrings.retry),
              ),
            ],
            data: (all) {
              final choices = all
                  .where((b) => b.isBundled && b.chapterCount <= 1)
                  .toList();
              if (choices.isEmpty) {
                return const [Text(LingferWelcomeStrings.empty)];
              }
              return [
                for (final book in choices)
                  _Starter(
                    book: book,
                    loading: opening == book.id,
                    onTap: opening == null ? () => onChoose(book) : null,
                  ),
              ];
            },
          ),
    );
  }
}

class _Starter extends StatelessWidget {
  const _Starter({
    required this.book,
    required this.loading,
    required this.onTap,
  });
  final BooklistItem book;
  final bool loading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final showCover = MediaQuery.textScalerOf(context).scale(16) < 22;
    final hint = TextStyle(
      color: palette.inkSecondary,
      fontSize: LingferTokens.fontSizeCaption,
      height: 1.4,
    );
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: LingferSurfaceCard(
        onTap: onTap,
        child: Row(
          children: [
            if (showCover) ...[
              SizedBox(
                width: LingferTokens.space32 * 2,
                child: ExcludeSemantics(
                  child: GeneratedBookCover(
                    title: book.title,
                    author: book.author,
                  ),
                ),
              ),
              const SizedBox(width: LingferTokens.space16),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: LingferTokens.space8,
                    runSpacing: LingferTokens.space4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      LingferLevelBadge(
                        label: book.tierLabel,
                        highlighted: true,
                      ),
                      if (book.wordCount > 0) Text(book.wordLabel, style: hint),
                      if (loading) const CupertinoActivityIndicator(),
                    ],
                  ),
                  const SizedBox(height: LingferTokens.space8),
                  Text(
                    book.title,
                    style: TextStyle(
                      fontFamily: LingferTokens.bodySerifFamily,
                      color: palette.ink,
                      fontSize: LingferTokens.fontSizeCardTitle,
                      fontWeight: FontWeight.w600,
                      height: 1.3,
                    ),
                  ),
                  if (book.titleZh.isNotEmpty) ...[
                    const SizedBox(height: LingferTokens.space4),
                    Text(
                      book.titleZh,
                      style: TextStyle(
                        color: palette.ink,
                        fontSize: LingferTokens.fontSizeCaption,
                      ),
                    ),
                  ],
                  const SizedBox(height: LingferTokens.space4),
                  Text(
                    book.summaryZh,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: hint,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
