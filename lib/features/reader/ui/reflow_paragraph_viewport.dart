import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show SelectedContent;
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/db/app_database.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../../settings/data/reading_prefs.dart';
import '../domain/reader_session_controller.dart';
import '../domain/paragraph_translation.dart';
import '../domain/reader_location.dart';
import 'glossed_paragraph_text.dart';
import 'paged_reader.dart';
import 'reader_page_layout.dart';
import 'vertical_text_anchors.dart';
import 'paragraph_translation_block.dart';
import 'selection_floating_capsule.dart';

export '../domain/paragraph_translation.dart';

/// Reflowable paragraph reader list wrapped in native `SelectionArea`
/// with custom `[译文 | 导读 | 复制 | 高亮]` capsule menu (`Stage G2` & `P3`).
class ReflowParagraphViewport extends StatefulWidget {
  const ReflowParagraphViewport({
    required this.window,
    required this.prefs,
    required this.showWordMarks,
    required this.showInlineZh,
    required this.isParallelMode,
    required this.manuallyTranslatedIds,
    required this.lexicon,
    required this.known,
    required this.vocab,
    required this.highlights,
    required this.positionsListener,
    required this.location,
    required this.anchors,
    required this.onPage,
    required this.helper,
    required this.flashingParagraphId,
    required this.expandedTranslations,
    required this.onScrollSettled,
    required this.onToggleToolbar,
    required this.onWordTap,
    required this.onSelectionPassageAction,
    required this.onTranslateParagraph,
    required this.onCollapseTranslation,
    this.flashingTargetWord,
    this.personalBoostLemmas = const <String>{},
    this.onScrollActiveChanged,
    this.onDismissToolbar,
    this.onFigureCitationTap,
    super.key,
  });

  final ReaderWindowData window;
  final ReadingPrefs prefs;
  final bool showWordMarks;
  final bool showInlineZh;
  final bool isParallelMode;
  final Set<String> manuallyTranslatedIds;
  final LexiconDataSource lexicon;
  final Set<String> known;
  final Set<String> vocab;
  final Set<String> personalBoostLemmas;
  final Set<String> highlights;
  final ItemPositionsListener positionsListener;
  final ReaderLocation location;
  final VerticalTextAnchors anchors;
  final ValueChanged<ReaderPage> onPage;
  final ReaderSessionHelper? helper;
  final String? flashingParagraphId;
  final String? flashingTargetWord;
  final Map<String, ParagraphTxState> expandedTranslations;
  final VoidCallback onScrollSettled;
  final ValueChanged<bool>? onScrollActiveChanged;
  final VoidCallback onToggleToolbar;
  final VoidCallback? onDismissToolbar;
  final ValueChanged<TappedWordContext> onWordTap;
  final void Function(
    String selectedText, {
    required bool openGuideTab,
    String? anchorId,
  })
  onSelectionPassageAction;
  final ValueChanged<Paragraph> onTranslateParagraph;
  final ValueChanged<String> onCollapseTranslation;
  final void Function(String kind, int number)? onFigureCitationTap;

  @override
  State<ReflowParagraphViewport> createState() =>
      _ReflowParagraphViewportState();
}

class _ReflowParagraphViewportState extends State<ReflowParagraphViewport> {
  final GlobalKey<SelectionAreaState> _selectionAreaKey =
      GlobalKey<SelectionAreaState>();
  SelectedContent? _selectedContent;
  Paragraph? _activePara;
  bool _hadSelectionAtPointerDown = false;
  Object? _layout;
  void _restoreOnResize() {
    if (widget.window.horizontal) return;
    final current = (
      MediaQuery.sizeOf(context),
      MediaQuery.textScalerOf(context),
      widget.prefs.readerFontSize,
      widget.prefs.spacingStep,
      widget.prefs.marginStep,
      widget.showInlineZh,
    );
    if (_layout == current) return;
    final first = _layout == null;
    _layout = current;
    final anchor = widget.location;
    if (first && anchor.offset == 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _layout == current) widget.anchors.restore(anchor);
    });
  }

  bool get _hasActiveSelection =>
      (_selectedContent?.plainText.trim().isNotEmpty ?? false);

  void _clearActiveSelection() {
    _selectionAreaKey.currentState?.selectableRegion.clearSelection();
    if (_selectedContent != null && mounted) {
      setState(() => _selectedContent = null);
    }
  }

  void _handleSelectionChanged(SelectedContent? content) {
    final prevHad = _hasActiveSelection;
    final nextHad = (content?.plainText.trim().isNotEmpty ?? false);
    _selectedContent = content;
    if (prevHad != nextHad && mounted) {
      setState(() {});
      if (nextHad) {
        widget.onDismissToolbar?.call();
      }
    }
  }

  void _handleEmptyMarginTap() {
    if (_hadSelectionAtPointerDown || _hasActiveSelection) {
      _clearActiveSelection();
      return;
    }
    widget.onToggleToolbar();
  }

  Widget _buildSelectionToolbar(
    BuildContext _,
    SelectableRegionState selectableState,
  ) {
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
        isHighlighted: para != null
            ? widget.highlights.contains(para.id)
            : null,
        onTranslate: () {
          selectableState.clearSelection();
          final target = text.isNotEmpty ? text : (para?.content ?? '');
          if (target.isNotEmpty) {
            widget.onSelectionPassageAction(
              target,
              anchorId: para?.id,
              openGuideTab: false,
            );
          }
        },
        onExplain: () {
          selectableState.clearSelection();
          final target = text.isNotEmpty ? text : (para?.content ?? '');
          if (target.isNotEmpty) {
            widget.onSelectionPassageAction(
              target,
              anchorId: para?.id,
              openGuideTab: true,
            );
          }
        },
        onToggleHighlight: (para != null && widget.helper != null)
            ? () {
                selectableState.clearSelection();
                widget.helper!.toggleHighlight(
                  bookId: widget.window.book.id,
                  paragraphId: para.id,
                );
              }
            : null,
        onDismiss: selectableState.clearSelection,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    _restoreOnResize();
    final mediaSize = MediaQuery.sizeOf(context);
    final isLandscape = mediaSize.width > mediaSize.height;
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final topChapterMargin = isLandscape ? 54.0 : 64.0;
    final bottomChapterMargin = 68.0 + safeBottom;

    return PopScope(
      canPop: !_hasActiveSelection,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _clearActiveSelection();
        }
      },
      child: Listener(
        onPointerDown: (_) => _hadSelectionAtPointerDown = _hasActiveSelection,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: _handleEmptyMarginTap,
          child: SafeArea(
            bottom: widget.window.horizontal,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: LingferTokens.readerMaxContentWidth,
                ),
                child: SelectionArea(
                  key: _selectionAreaKey,
                  onSelectionChanged: _handleSelectionChanged,
                  contextMenuBuilder: _buildSelectionToolbar,
                  child: widget.window.horizontal
                      ? PagedReader(
                          window: widget.window,
                          prefs: widget.prefs,
                          showInlineZh: widget.showInlineZh,
                          location: widget.location,
                          selectionActive: _hasActiveSelection,
                          onPage: widget.onPage,
                          buildSlice: (slice) => _buildParagraphItem(
                            context,
                            slice.paragraph,
                            slice: slice,
                          ),
                          onCenter: _handleEmptyMarginTap,
                          onDrag: widget.onScrollActiveChanged,
                          onDismissToolbar: widget.onDismissToolbar,
                        )
                      : GestureDetector(
                          key: widget.anchors.viewport,
                          behavior: HitTestBehavior.translucent,
                          onTap: _handleEmptyMarginTap,
                          child: NotificationListener<ScrollNotification>(
                            onNotification: (notification) {
                              if (notification is ScrollStartNotification) {
                                widget.onScrollActiveChanged?.call(true);
                              } else if (notification
                                  is ScrollEndNotification) {
                                widget.onScrollActiveChanged?.call(false);
                                widget.onScrollSettled();
                              }
                              return false;
                            },
                            child: ScrollablePositionedList.builder(
                              itemPositionsListener: widget.positionsListener,
                              initialScrollIndex:
                                  widget.window.firstIndex +
                                  widget.window.initialScrollIndex,
                              padding: EdgeInsets.fromLTRB(
                                widget.prefs.readerMargin,
                                topChapterMargin,
                                widget.prefs.readerMargin,
                                bottomChapterMargin,
                              ),
                              itemCount: widget.window.totalBookParagraphs,
                              itemBuilder: (context, index) {
                                final paragraph = widget.window.at(index);
                                if (paragraph == null) {
                                  return const SizedBox(
                                    height: 92,
                                    child: Center(
                                      child:
                                          CircularProgressIndicator.adaptive(),
                                    ),
                                  );
                                }
                                return _buildParagraphItem(context, paragraph);
                              },
                            ),
                          ),
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildParagraphItem(
    BuildContext context,
    Paragraph para, {
    ReaderSlice? slice,
  }) {
    final glosses = widget.showWordMarks
        ? (widget.helper?.glossesForParagraph(
                paragraph: para,
                userLevel: widget.prefs.userLevel,
                density: widget.prefs.glossDensity,
                glossEnabled: widget.prefs.glossEnabled,
                showInlineZh: widget.showInlineZh,
                adaptiveEnabled: widget.prefs.adaptiveGlossEnabled,
                knownLemmas: widget.known,
                vocabLemmas: widget.vocab,
                lexicon: widget.lexicon,
                personalBoostLemmas: widget.personalBoostLemmas,
              ) ??
              const <WordGloss>[])
        : const <WordGloss>[];
    final showTx =
        widget.isParallelMode || widget.manuallyTranslatedIds.contains(para.id);
    final tx = showTx && (slice == null || slice.isLast)
        ? widget.expandedTranslations[para.id]
        : null;

    return Listener(
      onPointerDown: (_) => _activePara = para,
      child: Padding(
        padding: slice != null
            ? EdgeInsets.zero
            : const EdgeInsets.only(bottom: LingferTokens.space16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            GlossedParagraphText(
              paragraphId: para.id,
              text: slice?.text ?? para.content,
              bodyKey: slice == null ? widget.anchors.keyFor(para.id) : null,
              sourceText: para.content,
              sourceOffset: slice?.start ?? 0,
              reserveGlossSpace: slice != null,
              lineSpacingDelta: widget.prefs.lineSpacingDelta,
              glosses: slice?.glosses(glosses) ?? glosses,
              fontSize: widget.prefs.readerFontSize,
              glossEnabled: widget.showInlineZh,
              showWordMarks: widget.showWordMarks,
              lexicon: widget.lexicon,
              isHighlighted: widget.highlights.contains(para.id),
              isFlashing: widget.flashingParagraphId == para.id,
              flashingTargetWord: widget.flashingParagraphId == para.id
                  ? widget.flashingTargetWord
                  : null,
              onCenterTap: () {
                if (_hadSelectionAtPointerDown || _hasActiveSelection) {
                  _clearActiveSelection();
                  return;
                }
                widget.onToggleToolbar();
              },
              onWordTap: (wordCtx) {
                if (_hadSelectionAtPointerDown || _hasActiveSelection) {
                  _clearActiveSelection();
                  return;
                }
                widget.onWordTap(wordCtx);
              },
              onFigureCitationTap: widget.onFigureCitationTap,
            ),
            if (tx != null)
              ParagraphTranslationBlock(
                isLoading: tx.isLoading,
                translationText: tx.text,
                errorText: tx.error,
                typography: widget.prefs.typographyScale,
                onCollapse: () => widget.onCollapseTranslation(para.id),
                requiresConsent: tx.requiresConsent,
                onRetry: tx.canRetry || tx.requiresConsent
                    ? () => widget.onTranslateParagraph(para)
                    : null,
              ),
          ],
        ),
      ),
    );
  }
}
