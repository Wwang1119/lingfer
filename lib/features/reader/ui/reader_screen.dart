import 'dart:async';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/ai/ai_client.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/providers.dart';
import '../../../core/errors/app_error.dart';
import '../../../shared/widgets/widgets.dart';
import '../../lexicon/data/lexicon_repository.dart';
import '../../settings/data/reading_prefs.dart';
import '../domain/parallel_translation_queue.dart';
import '../domain/reader_session_controller.dart';
import '../domain/reading_mode.dart';
import 'pdf_native_reader_view.dart';
import 'reader_mode_actions.dart';
import 'reader_sheets.dart';
import 'reader_toolbar.dart';
import 'reflow_paragraph_viewport.dart';

/// Full-screen vertical reader (`T2.5`–`T2.7`, `T3.3`, `T3.5`, `T3.6`, `Phase F`).
class ReaderScreen extends ConsumerStatefulWidget {
  const ReaderScreen({
    required this.bookId,
    this.initialParagraphId,
    this.trailingToolbarActionBuilder,
    super.key,
  });

  final String bookId;
  final String? initialParagraphId;
  final Widget? Function(BuildContext context, Book book)?
      trailingToolbarActionBuilder;

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen> {
  final ItemScrollController _scrollController = ItemScrollController();
  final ItemPositionsListener _positionsListener =
      ItemPositionsListener.create();

  ReaderSessionHelper? _helper;
  ParallelTranslationQueue? _parallelQueue;
  ReaderWindowData? _window;
  bool _isLoading = true;
  bool _toolbarVisible = false;
  bool _pdfOriginalMode = true;
  double _liveProgress = 0;
  String? _flashingParagraphId;
  Timer? _flashTimer;
  final Map<String, ParagraphTxState> _expandedTranslations =
      <String, ParagraphTxState>{};
  final Set<String> _manuallyTranslatedIds = <String>{};

  @override
  void initState() {
    super.initState();
    _positionsListener.itemPositions.addListener(_onPositionsChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadInitial());
  }

  Future<void> _loadInitial() async {
    final ai = ref.read(aiClientProvider);
    final helper = ReaderSessionHelper(
      booksDao: ref.read(booksDaoProvider),
      readerDao: ref.read(readerDaoProvider),
      aiClient: ai,
    );
    _helper = helper;
    _parallelQueue = ParallelTranslationQueue(aiClient: ai);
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
      if (data != null &&
          ReadingMode.resolveForBook(data.book) == ReadingMode.parallel) {
        _pdfOriginalMode = false;
      }
      if (widget.initialParagraphId != null) {
        _flashingParagraphId = widget.initialParagraphId;
        _flashTimer = Timer(const Duration(milliseconds: 1400), () {
          if (mounted) {
            setState(() => _flashingParagraphId = null);
          }
        });
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _triggerPrefetchAroundViewport());
  }

  void _triggerPrefetchAroundViewport() {
    dispatchViewportPrefetchAndParallel(
      ref: ref,
      window: _window,
      helper: _helper,
      parallelQueue: _parallelQueue,
      positions: _positionsListener.itemPositions.value,
      targetTranslations: _expandedTranslations,
      onStateMutated: () {
        if (mounted) setState(() {});
      },
    );
  }

  void _onPositionsChanged() {
    final pct = resolveAndScheduleTopProgress(
      bookId: widget.bookId,
      window: _window,
      helper: _helper,
      positions: _positionsListener.itemPositions.value,
    );
    if (pct != null && (pct - _liveProgress).abs() >= 0.01 && mounted) {
      setState(() => _liveProgress = pct);
    }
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

  Future<void> _translateParagraph(Paragraph para) async {
    _manuallyTranslatedIds.add(para.id);
    setState(() {
      _expandedTranslations[para.id] = const ParagraphTxState(isLoading: true);
    });
    try {
      final zh = await ref.read(aiClientProvider).translate(text: para.content);
      if (mounted) {
        setState(() {
          _expandedTranslations[para.id] = ParagraphTxState(text: zh);
        });
      }
    } on LingferError catch (err) {
      if (mounted) {
        setState(() {
          _expandedTranslations[para.id] = ParagraphTxState(
            error: err.userMessage,
          );
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _expandedTranslations[para.id] = const ParagraphTxState(
            error: LingferStrings.paragraphTranslationFailed,
          );
        });
      }
    }
  }

  Future<void> _setBookReadingMode(ReadingMode nextMode) async {
    final w = _window;
    if (w == null) return;
    final nextW = await persistBookReadingMode(
      ref: ref,
      window: w,
      nextMode: nextMode,
    );
    if (!mounted) return;
    setState(() {
      _window = nextW;
      if (nextMode == ReadingMode.parallel) {
        _pdfOriginalMode = false;
      } else {
        _parallelQueue?.clearPending();
      }
    });
    if (nextMode == ReadingMode.parallel) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _triggerPrefetchAroundViewport());
    }
  }

  Future<void> _toggleBookInlineZh(bool nextVal) async {
    final w = _window;
    if (w == null) return;
    final nextW = await persistBookInlineZh(
      ref: ref,
      window: w,
      nextVal: nextVal,
    );
    if (mounted) setState(() => _window = nextW);
  }

  @override
  void dispose() {
    _positionsListener.itemPositions.removeListener(_onPositionsChanged);
    _flashTimer?.cancel();
    _parallelQueue?.dispose();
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
              ? EmptyReaderFallback(onBack: () => context.pop())
              : _buildReaderBody(context, window),
    );
  }

  Widget _buildReaderBody(BuildContext context, ReaderWindowData window) {
    final prefs = ref.watch(readingPrefsProvider);
    final lexicon = ref.watch(lexiconDataSourceProvider).asData?.value ??
        InMemoryLexiconDataSource();
    final known = ref.watch(readerKnownLemmasProvider).asData?.value ??
        const <String>{};
    final vocab = ref.watch(readerVocabLemmasProvider).asData?.value ??
        const <String>{};
    final highlights =
        ref.watch(readerHighlightsProvider(widget.bookId)).asData?.value ??
            const <String>{};
    final activeMode = ReadingMode.resolveForBook(
      window.book,
      newBookDefaultOverride: ReadingMode.tryParse(prefs.newBookDefaultMode),
    );
    final showWordMarks = activeMode.showWordMarks;
    final showInlineZh = activeMode.resolveShowInlineZh(window.book.showInlineZh);
    final isPdfBook = window.book.sourceType == 'pdf' &&
        (Platform.isAndroid || Platform.isIOS) &&
        File(window.book.filePath).existsSync();
    final showNativePdf = isPdfBook && _pdfOriginalMode;

    return Stack(
      children: <Widget>[
        if (showNativePdf)
          PdfNativeReaderView(
            pdfPath: window.book.filePath,
            initialProgressPercent: _liveProgress,
            fallbackParagraphs: window.windowParagraphs,
            userLevel: prefs.userLevel,
            density: prefs.glossDensity,
            glossEnabled: showWordMarks,
            knownLemmas: known,
            vocabLemmas: vocab,
            lexicon: lexicon,
            onProgressChanged: (pct, nearestPara) {
              if ((pct - _liveProgress).abs() >= 0.01 && mounted) {
                setState(() => _liveProgress = pct);
              }
              if (nearestPara != null) {
                _helper?.scheduleProgressSave(
                  bookId: widget.bookId,
                  topParagraph: nearestPara,
                  totalBookParagraphs: window.totalBookParagraphs,
                );
              }
            },
            onCenterTap: () =>
                setState(() => _toolbarVisible = !_toolbarVisible),
            onWordTap: (wordCtx, prefetched) => openReaderWordLookupSheet(
              context: context,
              ref: ref,
              bookId: widget.bookId,
              wordCtx: wordCtx,
              savedVocabLemmas: vocab,
              activeMode: activeMode,
              paragraphs: window.windowParagraphs,
              helper: _helper,
              overridePrefetchedSense: prefetched,
              onTranslateParagraphFromLookup: (para) {
                setState(() => _pdfOriginalMode = false);
                _translateParagraph(para);
              },
            ),
          )
        else
          ReflowParagraphViewport(
            window: window,
            prefs: prefs,
            showWordMarks: showWordMarks,
            showInlineZh: showInlineZh,
            isParallelMode: activeMode == ReadingMode.parallel,
            manuallyTranslatedIds: _manuallyTranslatedIds,
            lexicon: lexicon,
            known: known,
            vocab: vocab,
            highlights: highlights,
            scrollController: _scrollController,
            positionsListener: _positionsListener,
            helper: _helper,
            flashingParagraphId: _flashingParagraphId,
            expandedTranslations: _expandedTranslations,
            onScrollSettled: _triggerPrefetchAroundViewport,
            onToggleToolbar: () =>
                setState(() => _toolbarVisible = !_toolbarVisible),
            onWordTap: (wordCtx) => openReaderWordLookupSheet(
              context: context,
              ref: ref,
              bookId: widget.bookId,
              wordCtx: wordCtx,
              savedVocabLemmas: vocab,
              activeMode: activeMode,
              paragraphs: window.windowParagraphs,
              helper: _helper,
              onTranslateParagraphFromLookup: _translateParagraph,
            ),
            onParagraphLongPress: (para) => dispatchReaderParagraphLongPress(
              context: context,
              para: para,
              mode: activeMode,
              highlights: highlights,
              helper: _helper,
              bookId: widget.bookId,
              onTranslate: _translateParagraph,
            ),
            onTranslateParagraph: _translateParagraph,
            onCollapseTranslation: (id) => setState(() {
              _manuallyTranslatedIds.remove(id);
              _expandedTranslations.remove(id);
            }),
          ),
        ReaderToolbarOverlay(
          visible: _toolbarVisible,
          bookTitle: window.book.title,
          progressPercent: _liveProgress,
          glossEnabled: showInlineZh,
          readingMode: activeMode,
          onReadingModeChanged: _setBookReadingMode,
          trailingAction: isPdfBook
              ? PdfModeTogglePill(
                  isOriginalLayout: _pdfOriginalMode,
                  onChanged: (v) => setState(() => _pdfOriginalMode = v),
                )
              : widget.trailingToolbarActionBuilder?.call(context, window.book),
          onBack: () => context.pop(),
          onOpenToc: () => LingferBottomSheetShell.show<void>(
            context: context,
            builder: (_) => TocBottomSheet(
              chapters: window.chapters,
              currentChapterIndex: window.activeChapterIndex,
              onSelectChapter: (idx) {
                setState(() => _pdfOriginalMode = false);
                _jumpToChapter(idx);
              },
            ),
          ),
          onOpenTypography: () => LingferBottomSheetShell.show<void>(
            context: context,
            builder: (_) => const ReaderTypographySheet(),
          ),
          onToggleGloss: () => _toggleBookInlineZh(!showInlineZh),
        ),
      ],
    );
  }
}
