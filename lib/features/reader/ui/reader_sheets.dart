import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/providers.dart';
import '../../../shared/widgets/widgets.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../../settings/data/reading_prefs.dart';

final readerKnownLemmasProvider = StreamProvider<Set<String>>(
  (ref) => ref.watch(vocabDaoProvider).watchKnownLemmas(),
);

final readerVocabLemmasProvider = StreamProvider<Set<String>>(
  (ref) => ref.watch(vocabDaoProvider).watchVocabLemmas(),
);

final readerHighlightsProvider = StreamProvider.family<Set<String>, String>(
  (ref, bookId) =>
      ref.watch(readerDaoProvider).watchHighlightedParagraphIds(bookId),
);

void showReaderParagraphActionSheet({
  required BuildContext context,
  required bool currentlyHighlighted,
  required VoidCallback onTranslate,
  required VoidCallback onToggleHighlight,
}) {
  showCupertinoModalPopup<void>(
    context: context,
    builder: (popupCtx) => CupertinoActionSheet(
      actions: <CupertinoActionSheetAction>[
        CupertinoActionSheetAction(
          onPressed: () {
            Navigator.of(popupCtx).pop();
            onTranslate();
          },
          child: const Text(LingferStrings.translateParagraph),
        ),
        CupertinoActionSheetAction(
          onPressed: () {
            Navigator.of(popupCtx).pop();
            onToggleHighlight();
          },
          child: Text(
            currentlyHighlighted
                ? LingferStrings.removeHighlight
                : LingferStrings.highlightParagraph,
          ),
        ),
      ],
      cancelButton: CupertinoActionSheetAction(
        isDefaultAction: true,
        onPressed: () => Navigator.of(popupCtx).pop(),
        child: const Text(LingferStrings.cancel),
      ),
    ),
  );
}

class EmptyReaderFallback extends StatelessWidget {
  const EmptyReaderFallback({required this.onBack, super.key});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(LingferTokens.space24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                LingferStrings.emptyLibraryTitle,
                style: TextStyle(
                  color: palette.ink,
                  fontSize: LingferTokens.fontSizeCardTitle,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: LingferTokens.space16),
              CupertinoButton(
                onPressed: onBack,
                child: const Text(LingferStrings.close),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Table of Contents bottom sheet (`T2.5`).
class TocBottomSheet extends StatelessWidget {
  const TocBottomSheet({
    required this.chapters,
    required this.currentChapterIndex,
    required this.onSelectChapter,
    super.key,
  });

  final List<Chapter> chapters;
  final int currentChapterIndex;
  final ValueChanged<int> onSelectChapter;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return LingferBottomSheetShell(
      title: LingferStrings.tableOfContents,
      child: ListView.separated(
        shrinkWrap: true,
        itemCount: chapters.length,
        separatorBuilder: (_, _) => Container(
          height: 1,
          color: palette.divider,
        ),
        itemBuilder: (context, index) {
          final chapter = chapters[index];
          final isSelected = index == currentChapterIndex;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              Navigator.of(context).pop();
              onSelectChapter(index);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(
                vertical: LingferTokens.space12,
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      chapter.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isSelected ? palette.brand : palette.ink,
                        fontSize: LingferTokens.fontSizeBody,
                        fontWeight:
                            isSelected ? FontWeight.w600 : FontWeight.normal,
                      ),
                    ),
                  ),
                  if (isSelected)
                    Icon(
                      CupertinoIcons.checkmark,
                      size: LingferTokens.fontSizeBody,
                      color: palette.brand,
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// "Aa" Typography, Theme, and Gloss Density panel (`T2.5` & `T2.6`).
class ReaderTypographySheet extends ConsumerWidget {
  const ReaderTypographySheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = LingferAppTheme.paletteOf(context);
    final prefs = ref.watch(readingPrefsProvider);
    final themeKind = ref.watch(themeKindProvider);

    return LingferBottomSheetShell(
      title: LingferStrings.typographyPanelTitle,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              LingferStrings.fontSizeLabel,
              style: TextStyle(
                color: palette.inkSecondary,
                fontSize: LingferTokens.fontSizeCaption,
              ),
            ),
            const SizedBox(height: LingferTokens.space8),
            CupertinoSlidingSegmentedControl<double>(
              groupValue: prefs.readerFontSize,
              children: <double, Widget>{
                for (final size in LingferTokens.readerFontSizes)
                  size: Text('${size.toInt()}'),
              },
              onValueChanged: (size) {
                if (size != null) {
                  ref.read(readingPrefsProvider.notifier).setReaderFontSize(size);
                }
              },
            ),
            const SizedBox(height: LingferTokens.space16),
            Text(
              LingferStrings.themeLabel,
              style: TextStyle(
                color: palette.inkSecondary,
                fontSize: LingferTokens.fontSizeCaption,
              ),
            ),
            const SizedBox(height: LingferTokens.space8),
            CupertinoSlidingSegmentedControl<LingferThemeKind>(
              groupValue: themeKind,
              children: const <LingferThemeKind, Widget>{
                LingferThemeKind.light: Text(LingferStrings.themeLight),
                LingferThemeKind.sepia: Text(LingferStrings.themeSepia),
                LingferThemeKind.dark: Text(LingferStrings.themeDark),
              },
              onValueChanged: (kind) {
                if (kind != null) {
                  ref.read(themeKindProvider.notifier).setTheme(kind);
                }
              },
            ),
            const SizedBox(height: LingferTokens.space16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Text(
                  LingferStrings.glossToggleLabel,
                  style: TextStyle(
                    color: palette.ink,
                    fontSize: LingferTokens.fontSizeBody,
                  ),
                ),
                CupertinoSwitch(
                  value: prefs.glossEnabled,
                  activeTrackColor: palette.brand,
                  onChanged: (enabled) {
                    ref.read(readingPrefsProvider.notifier).setGlossEnabled(enabled);
                  },
                ),
              ],
            ),
            if (prefs.glossEnabled) ...<Widget>[
              const SizedBox(height: LingferTokens.space12),
              Text(
                LingferStrings.glossDensityLabel,
                style: TextStyle(
                  color: palette.inkSecondary,
                  fontSize: LingferTokens.fontSizeCaption,
                ),
              ),
              const SizedBox(height: LingferTokens.space8),
              CupertinoSlidingSegmentedControl<GlossDensity>(
                groupValue: prefs.glossDensity,
                children: const <GlossDensity, Widget>{
                  GlossDensity.low: Text(LingferStrings.densityLow),
                  GlossDensity.medium: Text(LingferStrings.densityMedium),
                  GlossDensity.high: Text(LingferStrings.densityHigh),
                },
                onValueChanged: (density) {
                  if (density != null) {
                    ref
                        .read(readingPrefsProvider.notifier)
                        .setGlossDensity(density);
                  }
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}
