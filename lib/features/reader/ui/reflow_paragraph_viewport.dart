import 'package:flutter/widgets.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/db/app_database.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../../settings/data/reading_prefs.dart';
import '../domain/reader_session_controller.dart';
import 'glossed_paragraph_text.dart';
import 'paragraph_translation_block.dart';
import 'reader_sheets.dart';

class ParagraphTxState {
  const ParagraphTxState({
    this.isLoading = false,
    this.text,
    this.error,
  });

  final bool isLoading;
  final String? text;
  final String? error;
}

/// Reflowable paragraph reader list extracted from `ReaderScreen` (`T2.5`).
class ReflowParagraphViewport extends StatelessWidget {
  const ReflowParagraphViewport({
    required this.window,
    required this.prefs,
    required this.lexicon,
    required this.known,
    required this.vocab,
    required this.highlights,
    required this.scrollController,
    required this.positionsListener,
    required this.helper,
    required this.flashingParagraphId,
    required this.expandedTranslations,
    required this.onScrollSettled,
    required this.onToggleToolbar,
    required this.onWordTap,
    required this.onTranslateParagraph,
    required this.onCollapseTranslation,
    super.key,
  });

  final ReaderWindowData window;
  final ReadingPrefs prefs;
  final LexiconDataSource lexicon;
  final Set<String> known;
  final Set<String> vocab;
  final Set<String> highlights;
  final ItemScrollController scrollController;
  final ItemPositionsListener positionsListener;
  final ReaderSessionHelper? helper;
  final String? flashingParagraphId;
  final Map<String, ParagraphTxState> expandedTranslations;
  final VoidCallback onScrollSettled;
  final VoidCallback onToggleToolbar;
  final ValueChanged<TappedWordContext> onWordTap;
  final ValueChanged<Paragraph> onTranslateParagraph;
  final ValueChanged<String> onCollapseTranslation;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: LingferTokens.readerMaxContentWidth,
          ),
          child: NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              if (notification is ScrollEndNotification) {
                onScrollSettled();
              }
              return false;
            },
            child: ScrollablePositionedList.builder(
              itemScrollController: scrollController,
              itemPositionsListener: positionsListener,
              initialScrollIndex: window.initialScrollIndex,
              padding: const EdgeInsets.fromLTRB(
                LingferTokens.readerHorizontalPadding,
                LingferTokens.space32,
                LingferTokens.readerHorizontalPadding,
                LingferTokens.space32 * 2,
              ),
              itemCount: window.windowParagraphs.length,
              itemBuilder: (context, index) =>
                  _buildParagraphItem(context, window.windowParagraphs[index]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildParagraphItem(BuildContext context, Paragraph para) {
    final glosses = helper?.glossesForParagraph(
          paragraph: para,
          userLevel: prefs.userLevel,
          density: prefs.glossDensity,
          glossEnabled: prefs.glossEnabled,
          knownLemmas: known,
          vocabLemmas: vocab,
          lexicon: lexicon,
        ) ??
        const <WordGloss>[];
    final tx = expandedTranslations[para.id];

    return Padding(
      padding: const EdgeInsets.only(bottom: LingferTokens.space16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          GlossedParagraphText(
            paragraphId: para.id,
            text: para.content,
            glosses: glosses,
            fontSize: prefs.readerFontSize,
            glossEnabled: prefs.glossEnabled,
            lexicon: lexicon,
            isHighlighted: highlights.contains(para.id),
            isFlashing: flashingParagraphId == para.id,
            onCenterTap: onToggleToolbar,
            onWordTap: onWordTap,
            onParagraphLongPress: () => showReaderParagraphActionSheet(
              context: context,
              currentlyHighlighted: highlights.contains(para.id),
              onTranslate: () => onTranslateParagraph(para),
              onToggleHighlight: () => helper?.toggleHighlight(
                bookId: window.book.id,
                paragraphId: para.id,
              ),
            ),
          ),
          if (tx != null)
            ParagraphTranslationBlock(
              isLoading: tx.isLoading,
              translationText: tx.text,
              errorText: tx.error,
              onCollapse: () => onCollapseTranslation(para.id),
              onRetry: () => onTranslateParagraph(para),
            ),
        ],
      ),
    );
  }
}
