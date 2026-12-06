import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show SelectedContent;
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/db/app_database.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../../settings/data/reading_prefs.dart';
import '../domain/reader_session_controller.dart';
import 'glossed_paragraph_text.dart';
import 'paragraph_translation_block.dart';
import 'selection_floating_capsule.dart';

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

/// Reflowable paragraph reader list wrapped in native `SelectionArea`
/// with custom `[译文] [导读] [⋯]` capsule menu (`Stage G2`, Section 5.1).
class ReflowParagraphViewport extends StatefulWidget {
  const ReflowParagraphViewport({
    required this.window,
    required this.prefs,
    required this.showWordMarks,
    required this.showInlineZh,
    required this.isParallelMode,
    required this.longPressOpensDirectDrawer,
    required this.manuallyTranslatedIds,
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
    required this.onParagraphLongPress,
    required this.onSelectionPassageAction,
    required this.onTranslateParagraph,
    required this.onCollapseTranslation,
    this.onFigureCitationTap,
    super.key,
  });

  final ReaderWindowData window;
  final ReadingPrefs prefs;
  final bool showWordMarks;
  final bool showInlineZh;
  final bool isParallelMode;
  final bool longPressOpensDirectDrawer;
  final Set<String> manuallyTranslatedIds;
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
  final ValueChanged<Paragraph> onParagraphLongPress;
  final void Function(String selectedText, {required bool openGuideTab})
      onSelectionPassageAction;
  final ValueChanged<Paragraph> onTranslateParagraph;
  final ValueChanged<String> onCollapseTranslation;
  final void Function(String kind, int number)? onFigureCitationTap;

  @override
  State<ReflowParagraphViewport> createState() =>
      _ReflowParagraphViewportState();
}

class _ReflowParagraphViewportState extends State<ReflowParagraphViewport> {
  SelectedContent? _selectedContent;
  Paragraph? _activePara;
  Offset? _pressStartPos;
  Timer? _stationaryTimer;
  bool _suppressNextMenu = false;

  @override
  void dispose() {
    _stationaryTimer?.cancel();
    super.dispose();
  }

  void _onParaPointerDown(PointerDownEvent e, Paragraph para) {
    _activePara = para;
    _pressStartPos = e.position;
    _suppressNextMenu = false;
    _stationaryTimer?.cancel();
    if (!widget.longPressOpensDirectDrawer) return;
    _stationaryTimer = Timer(const Duration(milliseconds: 460), () {
      if (!mounted || _pressStartPos == null) return;
      _suppressNextMenu = true;
      widget.onParagraphLongPress(para);
    });
  }

  void _onParaPointerMove(PointerMoveEvent e) {
    if (_pressStartPos != null &&
        (e.position - _pressStartPos!).distance > 10.0) {
      _stationaryTimer?.cancel();
      _pressStartPos = null;
      _suppressNextMenu = false;
    }
  }

  void _onParaPointerEnd() {
    _stationaryTimer?.cancel();
    _pressStartPos = null;
  }

  Widget _buildSelectionToolbar(
    BuildContext _,
    SelectableRegionState selectableState,
  ) {
    if (_suppressNextMenu) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        selectableState.hideToolbar();
      });
      return const SizedBox.shrink();
    }
    final text = (_selectedContent?.plainText ?? '').trim();
    final para = _activePara;
    final anchor = selectableState.contextMenuAnchors.primaryAnchor;
    return CustomSingleChildLayout(
      delegate: TextSelectionToolbarLayoutDelegate(
        anchorAbove: anchor,
        anchorBelow:
            selectableState.contextMenuAnchors.secondaryAnchor ?? anchor,
      ),
      child: SelectionFloatingCapsule(
        selectedText: text,
        isHighlighted:
            para != null ? widget.highlights.contains(para.id) : null,
        onTranslate: () {
          selectableState.hideToolbar();
          final target = text.isNotEmpty ? text : (para?.content ?? '');
          if (target.isNotEmpty) {
            widget.onSelectionPassageAction(target, openGuideTab: false);
          }
        },
        onExplain: () {
          selectableState.hideToolbar();
          final target = text.isNotEmpty ? text : (para?.content ?? '');
          if (target.isNotEmpty) {
            widget.onSelectionPassageAction(target, openGuideTab: true);
          }
        },
        onSelectWholeParagraph: para != null
            ? () {
                selectableState.hideToolbar();
                widget.onSelectionPassageAction(
                  para.content,
                  openGuideTab: false,
                );
              }
            : null,
        onToggleHighlight: (para != null && widget.helper != null)
            ? () {
                selectableState.hideToolbar();
                widget.helper!.toggleHighlight(
                  bookId: widget.window.book.id,
                  paragraphId: para.id,
                );
              }
            : null,
        onDismiss: selectableState.hideToolbar,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: LingferTokens.readerMaxContentWidth,
          ),
          child: SelectionArea(
            onSelectionChanged: (content) => _selectedContent = content,
            contextMenuBuilder: _buildSelectionToolbar,
            child: NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                if (notification is ScrollEndNotification) {
                  widget.onScrollSettled();
                }
                return false;
              },
              child: ScrollablePositionedList.builder(
                itemScrollController: widget.scrollController,
                itemPositionsListener: widget.positionsListener,
                initialScrollIndex: widget.window.initialScrollIndex,
                padding: const EdgeInsets.fromLTRB(
                  LingferTokens.readerHorizontalPadding,
                  LingferTokens.space32,
                  LingferTokens.readerHorizontalPadding,
                  LingferTokens.space32 * 2,
                ),
                itemCount: widget.window.windowParagraphs.length,
                itemBuilder: (context, index) => _buildParagraphItem(
                  context,
                  widget.window.windowParagraphs[index],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildParagraphItem(BuildContext context, Paragraph para) {
    final glosses = widget.showWordMarks
        ? (widget.helper?.glossesForParagraph(
              paragraph: para,
              userLevel: widget.prefs.userLevel,
              density: widget.prefs.glossDensity,
              glossEnabled: true,
              knownLemmas: widget.known,
              vocabLemmas: widget.vocab,
              lexicon: widget.lexicon,
            ) ??
            const <WordGloss>[])
        : const <WordGloss>[];
    final showTx =
        widget.isParallelMode || widget.manuallyTranslatedIds.contains(para.id);
    final tx = showTx ? widget.expandedTranslations[para.id] : null;

    return Listener(
      onPointerDown: (e) => _onParaPointerDown(e, para),
      onPointerMove: _onParaPointerMove,
      onPointerUp: (_) => _onParaPointerEnd(),
      onPointerCancel: (_) => _onParaPointerEnd(),
      child: Padding(
        padding: const EdgeInsets.only(bottom: LingferTokens.space16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            GlossedParagraphText(
              paragraphId: para.id,
              text: para.content,
              glosses: glosses,
              fontSize: widget.prefs.readerFontSize,
              glossEnabled: widget.showInlineZh,
              showWordMarks: widget.showWordMarks,
              lexicon: widget.lexicon,
              isHighlighted: widget.highlights.contains(para.id),
              isFlashing: widget.flashingParagraphId == para.id,
              onCenterTap: widget.onToggleToolbar,
              onWordTap: widget.onWordTap,
              onFigureCitationTap: widget.onFigureCitationTap,
            ),
            if (tx != null)
              ParagraphTranslationBlock(
                isLoading: tx.isLoading,
                translationText: tx.text,
                errorText: tx.error,
                onCollapse: () => widget.onCollapseTranslation(para.id),
                onRetry: () => widget.onTranslateParagraph(para),
              ),
          ],
        ),
      ),
    );
  }
}
