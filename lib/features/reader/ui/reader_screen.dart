import 'dart:async';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/ai/ai_client.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/providers.dart';
import '../../../core/storage/book_storage_paths.dart';
import '../../lexicon/data/lexicon_repository.dart';
import '../../settings/data/reading_prefs.dart';
import '../../settings/ui/settings_privacy_sheet.dart';
import '../domain/parallel_translation_queue.dart';
import '../domain/pdf_continuous_zoom_controller.dart';
import '../domain/reader_session_controller.dart';
import '../domain/reading_mode.dart';
import '../domain/reader_location.dart';
import 'pdf_native_reader_view.dart';
import 'reader_mode_actions.dart';
import 'reader_sheets.dart';
import 'reflow_paragraph_viewport.dart';

part 'reader_navigation.dart';

/// Full-screen vertical reader (`T2.5`–`T2.7`, `T3.3`, `T3.5`, `T3.6`, `Phase F`).
class ReaderScreen extends ConsumerStatefulWidget {
  const ReaderScreen({
    required this.bookId,
    this.initialParagraphId,
    this.initialHighlightWord,
    this.trailingToolbarActionBuilder,
    super.key,
  });

  final String bookId;
  final String? initialParagraphId, initialHighlightWord;
  final Widget? Function(BuildContext context, Book book)?
  trailingToolbarActionBuilder;

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen>
    with WidgetsBindingObserver {
  ItemPositionsListener _positionsListener = ItemPositionsListener.create();
  final PdfViewZoomBridge _pdfZoomBridge = PdfViewZoomBridge();

  ReaderSessionHelper? _helper;
  ParallelTranslationQueue? _parallelQueue;
  ReaderWindowData? _window;
  bool _isLoading = true, _toolbarVisible = false, _pdfOriginalMode = true;
  bool _isActivelyScrolling = false, _pendingAdaptiveRefresh = false;
  int? _pdfJumpPage;
  double _pdfFraction = 0;
  ReaderLocation? _location, _previousLocation;
  int _navigationEpoch = 0;
  bool _loadingWindow = false;
  void _update(VoidCallback change) {
    if (mounted) setState(change);
  }

  double _liveProgress = 0;
  String? _flashingParagraphId, _flashingTargetWord;
  Timer? _flashTimer;
  final Map<String, ParagraphTxState> _expandedTranslations =
      <String, ParagraphTxState>{};
  final _manualRequests = <String, AiCancellation>{};
  void _cancelManualRequests() {
    for (final entry in _manualRequests.entries) {
      entry.value.cancel();
      _manuallyTranslatedIds.remove(entry.key);
      _expandedTranslations.remove(entry.key);
    }
    _manualRequests.clear();
  }

  final Set<String> _manuallyTranslatedIds = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _positionsListener.itemPositions.addListener(_onPositionsChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadInitial());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) unawaited(_helper?.flushProgress());
  }

  Future<void> _loadInitial() async {
    if (!mounted) return;
    final ai = ref.read(aiClientProvider);
    final helper = ReaderSessionHelper(
      booksDao: ref.read(booksDaoProvider),
      readerDao: ref.read(readerDaoProvider),
      vocabDao: ref.read(vocabDaoProvider),
      aiClient: ai,
    );
    _helper = helper;
    _parallelQueue = ParallelTranslationQueue(aiClient: ai);
    final data = await helper.loadBookWindow(
      bookId: widget.bookId,
      targetParagraphId: widget.initialParagraphId,
    );
    if (!mounted) return;
    setState(() {
      _window = data;
      if (data != null && data.windowParagraphs.isNotEmpty) {
        final p = data.windowParagraphs[data.initialScrollIndex];
        final resume = widget.initialParagraphId == null;
        _pdfJumpPage =
            (resume ? data.book.progressPdfPage : null) ?? p.sourcePdfPage;
        _pdfFraction = resume ? data.book.progressPdfFraction ?? 0 : 0;
        _location = ReaderLocation(
          p,
          offset: resume ? data.book.progressOffset ?? 0 : 0,
        );
        if (data.book.readingMode == ReadingMode.parallel.storageKey &&
            !data.isImageOnlyPdf) {
          _pdfOriginalMode = false;
        }
      }
      _liveProgress = data?.book.progressPercent ?? 0;
      _isLoading = false;
      if (widget.initialParagraphId != null) {
        _flashingParagraphId = widget.initialParagraphId;
        _flashingTargetWord = widget.initialHighlightWord;
        if (data?.book.sourceType == 'pdf' &&
            widget.initialHighlightWord != null) {
          _pdfOriginalMode = false;
        }
        _flashTimer = Timer(const Duration(milliseconds: 2200), () {
          if (mounted) {
            setState(() {
              _flashingParagraphId = null;
              _flashingTargetWord = null;
            });
          }
        });
      }
    });
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _triggerPrefetchAroundViewport(),
    );
  }

  void _triggerPrefetchAroundViewport() {
    if (!mounted || (_pdfOriginalMode && isNativePdfBookAvailable(_window))) {
      return;
    }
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

  Future<void> _comprehend(
    ReaderWindowData w,
    ReadingMode m,
    String t, {
    String? anchorId,
    int? sourcePdfPage,
    bool guide = false,
  }) => openPassageComprehensionDrawer(
    context: context,
    window: w,
    activeMode: m,
    selectedText: t,
    anchorParagraphId: anchorId,
    sourcePdfPage: sourcePdfPage,
    openGuideTab: guide,
  );

  Future<void> _jumpToFigure(
    ReaderWindowData w,
    String kind,
    int numVal,
  ) async {
    final p = await resolvePdfFigureOrTablePage(
      ref: ref,
      window: w,
      kind: kind,
      number: numVal,
    );
    if (!mounted) return;
    if (p == null) {
      _notice('未能确认图表所在页，请在原版中查看。');
      return;
    }
    _previousLocation = _location;
    _openPdfPage(p, 0);
  }

  Future<void> _translateParagraph(Paragraph para) async {
    final ai = ref.read(aiClientProvider);
    if (ai.canEnableAliyun && !ai.aliyunAllowed) {
      await SettingsPrivacySheet.showForReading(context);
      if (!mounted || !ai.aliyunAllowed) return;
    }
    _parallelQueue?.cancel(para.id);
    _manualRequests.remove(para.id)?.cancel();
    final cancellation = _manualRequests[para.id] = AiCancellation();
    await translateSingleParagraphInline(
      cancellation: cancellation,
      ref: ref,
      para: para,
      manuallyTranslatedIds: _manuallyTranslatedIds,
      expandedTranslations: _expandedTranslations,
      isMounted: () => mounted,
      onStateMutated: () => setState(() {}),
    );
    if (mounted && identical(_manualRequests[para.id], cancellation)) {
      _manualRequests.remove(para.id);
      if (_expandedTranslations[para.id]?.text != null) {
        _triggerPrefetchAroundViewport();
      }
    }
  }

  Future<void> _setBookReadingMode(ReadingMode nextMode) async {
    final w = _window;
    if (w == null) return;
    _helper?.cancelPrefetch();
    final nextW = await persistBookReadingMode(
      ref: ref,
      window: w,
      nextMode: nextMode,
    );
    if (!mounted) return;
    setState(() {
      _window = _window?.copyWithBook(nextW.book);
      if (nextMode == ReadingMode.parallel) {
        _pdfOriginalMode = false;
      } else {
        _parallelQueue?.clearPending();
      }
    });
    if (nextMode == ReadingMode.parallel) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _triggerPrefetchAroundViewport(),
      );
    }
  }

  Future<void> _toggleBookInlineZh(bool nextVal) async {
    final w = _window;
    if (w == null) return;
    if (nextVal && !ref.read(readingPrefsProvider).glossEnabled) {
      await ref.read(readingPrefsProvider.notifier).setGlossEnabled(true);
    }
    final nextW = await persistBookInlineZh(
      ref: ref,
      window: w,
      nextVal: nextVal,
    );
    if (mounted) setState(() => _window = _window?.copyWithBook(nextW.book));
  }

  void _refreshAdaptiveWindowAfterMutation() {
    final h = _helper;
    if (h == null) return;
    if (_isActivelyScrolling) {
      _pendingAdaptiveRefresh = true;
      return;
    }
    h.refreshWindowAdaptiveSignals(forceUpdateVisible: false).then((_) {
      if (mounted && !_isActivelyScrolling) setState(() {});
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _positionsListener.itemPositions.removeListener(_onPositionsChanged);
    _flashTimer?.cancel();
    _cancelManualRequests();
    _parallelQueue?.dispose();
    _helper?.dispose();
    _pdfZoomBridge.dispose();
    super.dispose();
  }

  void _dismissToolbarIfVisible() {
    if (_toolbarVisible && mounted) setState(() => _toolbarVisible = false);
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(readingPrefsProvider.select((p) => p.adaptiveGlossEnabled))) {
      ref.listen<AsyncValue<int>>(readerAdaptiveMutationTickProvider, (_, _) {
        _refreshAdaptiveWindowAfterMutation();
      });
    }
    final palette = LingferAppTheme.paletteOf(context);
    final window = _window;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: LingferAppTheme.systemOverlayStyleFor(palette.kind),
      child: Scaffold(
        backgroundColor: palette.background,
        body: _isLoading
            ? const Center(child: CupertinoActivityIndicator())
            : (window == null || window.windowParagraphs.isEmpty)
            ? EmptyReaderFallback(onBack: () => context.pop())
            : _buildReaderBody(context, window),
      ),
    );
  }

  Widget _buildReaderBody(BuildContext context, ReaderWindowData window) {
    final prefs = ref.watch(readingPrefsProvider);
    final lexicon =
        ref.watch(lexiconDataSourceProvider).asData?.value ??
        InMemoryLexiconDataSource();
    final known =
        ref.watch(readerKnownLemmasProvider).asData?.value ?? const <String>{};
    final vocab =
        ref.watch(readerVocabLemmasProvider).asData?.value ?? const <String>{};
    final boost = prefs.adaptiveGlossEnabled
        ? (ref.watch(readerPersonalBoostLemmasProvider).asData?.value ??
              const <String>{})
        : const <String>{};
    final highlights =
        ref.watch(readerHighlightsProvider(widget.bookId)).asData?.value ??
        const <String>{};
    final isEnglish = prefs.readingLanguage.isEnglish;
    final activeMode = ReadingMode.resolveForBook(
      window.book,
      newBookDefaultOverride: ReadingMode.tryParse(prefs.newBookDefaultMode),
    );
    final showWordMarks = isEnglish && activeMode.showWordMarks;
    final showInlineZh =
        isEnglish &&
        prefs.glossEnabled &&
        activeMode.resolveShowInlineZh(window.book.showInlineZh);
    final resolvedPdfPath = BookStoragePaths.resolvePath(window.book.filePath);
    final isPdfBook =
        window.book.sourceType == 'pdf' &&
        (Platform.isAndroid || Platform.isIOS) &&
        resolvedPdfPath != null &&
        File(resolvedPdfPath).existsSync();
    if (window.isImageOnlyPdf && !isPdfBook) {
      return SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('这本书是扫描件，原版 PDF 已不可用。请从书架重新导入原文件。'),
                CupertinoButton(
                  onPressed: () => context.pop(),
                  child: const Text('回到书架'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final showNativePdf = isPdfBook && _pdfOriginalMode;
    final nativePdfInlineZh =
        isEnglish && prefs.glossEnabled && (window.book.showInlineZh ?? true);

    return Stack(
      children: <Widget>[
        if (showNativePdf)
          PdfNativeReaderView(
            key: ValueKey(_navigationEpoch),
            pdfPath: resolvedPdfPath,
            initialPageFraction: _pdfFraction,
            languageCode: prefs.readingLanguage.code,
            initialProgressPercent: _liveProgress,
            jumpToPageRequest: _pdfJumpPage,
            zoomBridge: _pdfZoomBridge,
            fallbackParagraphs: window.windowParagraphs,
            userLevel: prefs.userLevel,
            density: prefs.glossDensity,
            glossEnabled: nativePdfInlineZh,
            adaptiveEnabled: prefs.adaptiveGlossEnabled,
            vocabDao: ref.read(vocabDaoProvider),
            knownLemmas: known,
            vocabLemmas: vocab,
            personalBoostLemmas: boost,
            lexicon: lexicon,
            toolbarVisible: _toolbarVisible,
            onDismissToolbar: _dismissToolbarIfVisible,
            onLocationChanged: _onPdfLocation,
            onCenterTap: () =>
                setState(() => _toolbarVisible = !_toolbarVisible),
            onPassageSelected: (txt, page, {required openGuideTab}) =>
                _comprehend(
                  window,
                  activeMode,
                  txt,
                  sourcePdfPage: page,
                  guide: openGuideTab,
                ),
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
              onTranslateParagraphFromLookup: (p) =>
                  _comprehend(window, activeMode, p.content, anchorId: p.id),
            ),
          )
        else
          ReflowParagraphViewport(
            key: ValueKey(_navigationEpoch),
            window: window,
            prefs: prefs,
            showWordMarks: showWordMarks,
            showInlineZh: showInlineZh,
            isParallelMode: activeMode == ReadingMode.parallel,
            manuallyTranslatedIds: _manuallyTranslatedIds,
            lexicon: lexicon,
            known: known,
            vocab: vocab,
            personalBoostLemmas: boost,
            highlights: highlights,
            positionsListener: _positionsListener,
            helper: _helper,
            flashingParagraphId: _flashingParagraphId,
            flashingTargetWord: _flashingTargetWord,
            expandedTranslations: _expandedTranslations,
            onScrollActiveChanged: (scrolling) {
              _isActivelyScrolling = scrolling;
              if (scrolling) _helper?.cancelPrefetch();
              if (!scrolling && _pendingAdaptiveRefresh) {
                _pendingAdaptiveRefresh = false;
                _refreshAdaptiveWindowAfterMutation();
              }
            },
            onScrollSettled: _triggerPrefetchAroundViewport,
            onToggleToolbar: () =>
                setState(() => _toolbarVisible = !_toolbarVisible),
            onDismissToolbar: _dismissToolbarIfVisible,
            onWordTap: (wordCtx) {
              if (!isEnglish) return;
              openReaderWordLookupSheet(
                context: context,
                ref: ref,
                bookId: widget.bookId,
                wordCtx: wordCtx,
                savedVocabLemmas: vocab,
                activeMode: activeMode,
                paragraphs: window.windowParagraphs,
                helper: _helper,
                onTranslateParagraphFromLookup: (p) =>
                    _comprehend(window, activeMode, p.content, anchorId: p.id),
              );
            },
            onFigureCitationTap: isPdfBook
                ? (k, n) => _jumpToFigure(window, k, n)
                : null,
            onSelectionPassageAction:
                (txt, {required openGuideTab, anchorId}) => _comprehend(
                  window,
                  activeMode,
                  txt,
                  anchorId: anchorId,
                  guide: openGuideTab,
                ),
            onTranslateParagraph: _translateParagraph,
            onCollapseTranslation: (id) => setState(() {
              _parallelQueue?.collapse(id);
              _manualRequests.remove(id)?.cancel();
              _manuallyTranslatedIds.remove(id);
              _expandedTranslations.remove(id);
            }),
          ),
        buildConfiguredReaderToolbar(
          context: context,
          window: window,
          visible: _toolbarVisible,
          progressPercent: _liveProgress,
          showInlineZh: showNativePdf ? nativePdfInlineZh : showInlineZh,
          activeMode: activeMode,
          isPdfBook: isPdfBook,
          pdfOriginalMode: _pdfOriginalMode,
          pdfZoomBridge: _pdfZoomBridge,
          isEnglishLanguage: isEnglish,
          onPdfModeChanged: _switchPdfMode,
          onReadingModeChanged: _setBookReadingMode,
          location: _location!,
          onJumpChapter: (idx) => _navigate(chapter: idx),
          onBookmark: _jumpBookmark,
          onReturn: _previousLocation == null ? null : _returnToPrevious,
          onToggleInlineZh: () => _toggleBookInlineZh(
            !(showNativePdf ? nativePdfInlineZh : showInlineZh),
          ),
          trailingToolbarActionBuilder: widget.trailingToolbarActionBuilder,
        ),
      ],
    );
  }
}
