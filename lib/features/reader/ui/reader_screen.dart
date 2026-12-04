import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/providers.dart';
import '../../../shared/widgets/widgets.dart';
import '../../lexicon/data/lexicon_repository.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../../settings/data/reading_prefs.dart';
import '../domain/reader_session_controller.dart';
import 'glossed_paragraph_text.dart';
import 'reader_sheets.dart';
import 'reader_toolbar.dart';
import 'word_lookup_sheet.dart';

final _knownLemmasStreamProvider = StreamProvider<Set<String>>(
  (ref) => ref.watch(vocabDaoProvider).watchKnownLemmas(),
);

final _vocabLemmasStreamProvider = StreamProvider<Set<String>>(
  (ref) => ref.watch(vocabDaoProvider).watchVocabLemmas(),
);

final _highlightsStreamProvider = StreamProvider.family<Set<String>, String>(
  (ref, bookId) => ref.watch(readerDaoProvider).watchHighlightedParagraphIds(bookId),
);

/// Full-screen vertical reader with ruby glosses and lookup sheet (`T2.5`–`T2.7`).
class ReaderScreen extends ConsumerStatefulWidget {
  const ReaderScreen({
    required this.bookId,
    this.initialParagraphId,
    super.key,
  });

  final String bookId;
  final String? initialParagraphId;

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen> {
  final ItemScrollController _scrollController = ItemScrollController();
  final ItemPositionsListener _positionsListener =
      ItemPositionsListener.create();

  ReaderSessionHelper? _helper;
  ReaderWindowData? _window;
  bool _isLoading = true;
  bool _toolbarVisible = false;
  double _liveProgress = 0;
  String? _flashingParagraphId;
  Timer? _flashTimer;

  @override
  void initState() {
    super.initState();
    _positionsListener.itemPositions.addListener(_onPositionsChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadInitial());
  }

  Future<void> _loadInitial() async {
    final helper = ReaderSessionHelper(
      booksDao: ref.read(booksDaoProvider),
      readerDao: ref.read(readerDaoProvider),
    );
    _helper = helper;
    final data = await helper.loadBookWindow(
      bookId: widget.bookId,
      targetParagraphId: widget.initialParagraphId,
    );
    if (!mounted) {
      return;
    }
    setState(() {
      _window = data;
      _liveProgress = data?.book.progressPercent ?? 0;
      _isLoading = false;
      if (widget.initialParagraphId != null) {
        _flashingParagraphId = widget.initialParagraphId;
        _flashTimer = Timer(const Duration(milliseconds: 1400), () {
          if (mounted) {
            setState(() => _flashingParagraphId = null);
          }
        });
      }
    });
  }

  void _onPositionsChanged() {
    final window = _window;
    final helper = _helper;
    final positions = _positionsListener.itemPositions.value;
    if (window == null ||
        helper == null ||
        positions.isEmpty ||
        window.windowParagraphs.isEmpty) {
      return;
    }

    ItemPosition? topItem;
    for (final pos in positions) {
      if (pos.itemTrailingEdge > 0) {
        if (topItem == null || pos.index < topItem.index) {
          topItem = pos;
        }
      }
    }
    if (topItem == null || topItem.index >= window.windowParagraphs.length) {
      return;
    }

    final topPara = window.windowParagraphs[topItem.index];
    final pct = window.totalBookParagraphs <= 1
        ? 1.0
        : (topPara.index / (window.totalBookParagraphs - 1)).clamp(0.0, 1.0);
    if ((pct - _liveProgress).abs() >= 0.01 && mounted) {
      setState(() => _liveProgress = pct);
    }

    helper.scheduleProgressSave(
      bookId: widget.bookId,
      topParagraph: topPara,
      totalBookParagraphs: window.totalBookParagraphs,
    );
  }

  Future<void> _jumpToChapter(int chapterIndex) async {
    final helper = _helper;
    if (helper == null) {
      return;
    }
    setState(() => _isLoading = true);
    final nextWindow = await helper.loadBookWindow(
      bookId: widget.bookId,
      targetChapterIndex: chapterIndex,
    );
    if (!mounted) {
      return;
    }
    setState(() {
      _window = nextWindow;
      _isLoading = false;
    });
    if (nextWindow != null &&
        nextWindow.windowParagraphs.isNotEmpty &&
        _scrollController.isAttached) {
      _scrollController.jumpTo(index: nextWindow.initialScrollIndex);
    }
  }

  @override
  void dispose() {
    _positionsListener.itemPositions.removeListener(_onPositionsChanged);
    _flashTimer?.cancel();
    _helper?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final window = _window;

    return Scaffold(
      backgroundColor: palette.background,
      body: _isLoading
          ? const Center(child: CupertinoActivityIndicator())
          : (window == null || window.windowParagraphs.isEmpty)
              ? _EmptyReaderFallback(onBack: () => context.pop())
              : _buildReaderBody(context, window),
    );
  }

  Widget _buildReaderBody(BuildContext context, ReaderWindowData window) {
    final prefs = ref.watch(readingPrefsProvider);
    final lexiconAsync = ref.watch(lexiconDataSourceProvider);
    final lexicon = lexiconAsync.asData?.value ?? InMemoryLexiconDataSource();
    final known = ref.watch(_knownLemmasStreamProvider).asData?.value ??
        const <String>{};
    final vocab = ref.watch(_vocabLemmasStreamProvider).asData?.value ??
        const <String>{};
    final highlights =
        ref.watch(_highlightsStreamProvider(widget.bookId)).asData?.value ??
            const <String>{};

    return Stack(
      children: <Widget>[
        SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: LingferTokens.readerMaxContentWidth,
              ),
              child: ScrollablePositionedList.builder(
                itemScrollController: _scrollController,
                itemPositionsListener: _positionsListener,
                initialScrollIndex: window.initialScrollIndex,
                padding: const EdgeInsets.fromLTRB(
                  LingferTokens.readerHorizontalPadding,
                  LingferTokens.space32,
                  LingferTokens.readerHorizontalPadding,
                  LingferTokens.space32 * 2,
                ),
                itemCount: window.windowParagraphs.length,
                itemBuilder: (context, index) {
                  final para = window.windowParagraphs[index];
                  final glosses = _helper?.glossesForParagraph(
                        paragraph: para,
                        userLevel: prefs.userLevel,
                        density: prefs.glossDensity,
                        glossEnabled: prefs.glossEnabled,
                        knownLemmas: known,
                        vocabLemmas: vocab,
                        lexicon: lexicon,
                      ) ??
                      const <WordGloss>[];

                  return Padding(
                    padding: const EdgeInsets.only(
                      bottom: LingferTokens.space16,
                    ),
                    child: GlossedParagraphText(
                      paragraphId: para.id,
                      text: para.content,
                      glosses: glosses,
                      fontSize: prefs.readerFontSize,
                      glossEnabled: prefs.glossEnabled,
                      lexicon: lexicon,
                      isHighlighted: highlights.contains(para.id),
                      isFlashing: _flashingParagraphId == para.id,
                      onCenterTap: () =>
                          setState(() => _toolbarVisible = !_toolbarVisible),
                      onWordTap: (wordCtx) =>
                          _openWordLookup(context, wordCtx, vocab),
                      onParagraphLongPress: () => _openParagraphMenu(
                        context,
                        para,
                        highlights.contains(para.id),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
        ReaderToolbarOverlay(
          visible: _toolbarVisible,
          bookTitle: window.book.title,
          progressPercent: _liveProgress,
          glossEnabled: prefs.glossEnabled,
          onBack: () => context.pop(),
          onOpenToc: () => LingferBottomSheetShell.show<void>(
            context: context,
            builder: (_) => TocBottomSheet(
              chapters: window.chapters,
              currentChapterIndex: window.activeChapterIndex,
              onSelectChapter: _jumpToChapter,
            ),
          ),
          onOpenTypography: () => LingferBottomSheetShell.show<void>(
            context: context,
            builder: (_) => const ReaderTypographySheet(),
          ),
          onToggleGloss: () => ref
              .read(readingPrefsProvider.notifier)
              .setGlossEnabled(!prefs.glossEnabled),
        ),
      ],
    );
  }

  Future<void> _openWordLookup(
    BuildContext context,
    TappedWordContext wordCtx,
    Set<String> savedVocabLemmas,
  ) async {
    final vocabDao = ref.read(vocabDaoProvider);
    final existingSource =
        await vocabDao.getVocabWithSourceByLemma(wordCtx.lemma);
    if (!context.mounted) {
      return;
    }

    await LingferBottomSheetShell.show<void>(
      context: context,
      builder: (sheetCtx) => WordLookupSheet(
        contextInfo: wordCtx,
        isAlreadySaved: savedVocabLemmas.contains(wordCtx.lemma),
        firstEncounterBookTitle: existingSource?.bookTitle,
        firstEncounterSentence: existingSource?.entry.sentence,
        onMarkKnown: () async {
          await vocabDao.markWordKnown(wordCtx.lemma, DateTime.now());
          _helper?.invalidateGlossCache();
          if (sheetCtx.mounted) {
            Navigator.of(sheetCtx).pop();
          }
        },
        onSaveVocab: () {
          Navigator.of(sheetCtx).pop();
        },
      ),
    );
  }

  void _openParagraphMenu(
    BuildContext context,
    Paragraph para,
    bool currentlyHighlighted,
  ) {
    showCupertinoModalPopup<void>(
      context: context,
      builder: (popupCtx) => CupertinoActionSheet(
        actions: <CupertinoActionSheetAction>[
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.of(popupCtx).pop();
              _helper?.toggleHighlight(
                bookId: widget.bookId,
                paragraphId: para.id,
              );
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
}

class _EmptyReaderFallback extends StatelessWidget {
  const _EmptyReaderFallback({required this.onBack});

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
