import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/providers.dart';
import '../../../shared/widgets/widgets.dart';
import 'selection_floating_capsule.dart';

export 'reader_typography_sheet.dart';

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
  VoidCallback? onExplain,
  String paragraphText = '',
}) {
  LingferBottomSheetShell.show<void>(
    context: context,
    builder: (sheetCtx) => LingferBottomSheetShell(
      maxHeightFactor: 0.36,
      child: Center(
        child: SelectionFloatingCapsule(
          selectedText: paragraphText,
          isHighlighted: currentlyHighlighted,
          onTranslate: () {
            Navigator.of(sheetCtx).pop();
            onTranslate();
          },
          onExplain: () {
            Navigator.of(sheetCtx).pop();
            (onExplain ?? onTranslate)();
          },
          onToggleHighlight: () {
            Navigator.of(sheetCtx).pop();
            onToggleHighlight();
          },
          onDismiss: () => Navigator.of(sheetCtx).pop(),
        ),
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
