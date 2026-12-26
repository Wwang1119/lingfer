import 'dart:async';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/ai/ai_client.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/providers.dart';
import '../../../core/storage/book_storage_paths.dart';
import '../../../shared/widgets/widgets.dart';
import '../../importer/data/pdf_importer.dart';
import '../../importer/data/scan_import_service.dart';
import '../../lexicon/data/lexicon_repository.dart';
import '../../paper_guide/data/paper_indexer.dart';
import '../../paper_guide/domain/paper_index.dart';
import '../../paper_guide/ui/paper_guide_sheet.dart';
import '../../settings/data/reading_prefs.dart';
import '../../settings/ui/settings_privacy_sheet.dart';
import '../data/reader_signal_providers.dart';
import '../domain/parallel_translation_queue.dart';
import '../domain/pdf_continuous_zoom_controller.dart';
import '../domain/reader_session_controller.dart';
import '../domain/reading_mode.dart';
import '../domain/reader_location.dart';
import '../domain/reader_focus.dart';
import 'pdf_native_reader_view.dart';
import 'reader_mode_actions.dart';
import 'reader_sheets.dart';
import 'scan_append_action.dart';
import 'reflow_paragraph_viewport.dart';
import 'reader_page_layout.dart';
import 'vertical_text_anchors.dart';

part 'reader_navigation.dart';
part 'reader_paper_guide.dart';
part 'reader_body.dart';

/// Reader shell shared by vertical, paginated and native PDF views.
class ReaderScreen extends ConsumerStatefulWidget {
  const ReaderScreen({
    required this.bookId,
    this.initialParagraphId,
    this.initialHighlightWord,
    this.initialWordOffset,
    this.trailingToolbarActionBuilder,
    super.key,
  });

  final String bookId;
  final String? initialParagraphId, initialHighlightWord;
  final int? initialWordOffset;
  final Widget? Function(BuildContext context, Book book)?
  trailingToolbarActionBuilder;

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen>
    with WidgetsBindingObserver {
  VerticalTextAnchors _anchors = VerticalTextAnchors();
  List<int> _pageIndices = const [];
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
  bool _loadingWindow = false, _loadFailed = false;
  void _update(VoidCallback change) {
    if (mounted) setState(change);
  }

  double _liveProgress = 0;
  final _paper = PaperVisit();
  bool _readingEvidence = false, _showingPaper = false;
  ReaderFocus? _focus;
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
    if (!_isLoading) {
      setState(() {
        _isLoading = true;
        _loadFailed = false;
      });
    }
    _helper?.dispose();
    _parallelQueue?.dispose();
    _helper = null;
    _parallelQueue = null;
    try {
      await _readInitialWindow();
    } catch (_) {
      if (mounted) {
        setState(() {
          _loadFailed = true;
          _isLoading = false;
          _window = null;
        });
      }
    }
  }

  Future<void> _readInitialWindow() async {
    final ai = ref.read(aiClientProvider);
    final helper = ReaderSessionHelper(
      booksDao: ref.read(booksDaoProvider),
      readerDao: ref.read(readerDaoProvider),
      vocabDao: ref.read(vocabDaoProvider),
      signalSource: () =>
          mounted ? signalOptions(ref.read(readerSignalInputsProvider)) : null,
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
        final target = p.id == widget.initialParagraphId;
        final range = target
            ? ReaderFocus.validatedWord(
                p.content,
                widget.initialHighlightWord,
                widget.initialWordOffset,
              )
            : null;
        _location = ReaderLocation(
          p,
          offset: resume ? data.book.progressOffset ?? 0 : range?.start ?? 0,
        );
        if (target) {
          _flash(p.id, range);
          if (data.book.sourceType == 'pdf' &&
              widget.initialHighlightWord != null) {
            _pdfOriginalMode = false;
          }
        }
        if (data.book.readingMode == ReadingMode.parallel.storageKey &&
            !data.isImageOnlyPdf) {
          _pdfOriginalMode = false;
        }
      }
      _liveProgress = data?.book.progressPercent ?? 0;
      _isLoading = false;
    });
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _triggerPrefetchAroundViewport(),
    );
  }

  void _triggerPrefetchAroundViewport() {
    if (_showingPaper || _readingEvidence) return;
    if (!mounted || (_pdfOriginalMode && isNativePdfBookAvailable(_window))) {
      return;
    }
    if (_window?.horizontal == true && _pageIndices.isEmpty) return;
    dispatchViewportPrefetchAndParallel(
      ref: ref,
      window: _window,
      helper: _helper,
      parallelQueue: _parallelQueue,
      positions: _window?.horizontal == true
          ? _pageIndices.map(
              (index) => ItemPosition(
                index: index,
                itemLeadingEdge: 0,
                itemTrailingEdge: 1,
              ),
            )
          : _positionsListener.itemPositions.value,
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

  void _refreshAdaptiveWindowAfterMutation({bool force = false}) {
    final h = _helper;
    if (h == null) return;
    if (!force && _isActivelyScrolling) {
      _pendingAdaptiveRefresh = true;
      return;
    }
    h.refreshWindowAdaptiveSignals(forceUpdateVisible: force).then((_) {
      if (mounted && h == _helper && (force || !_isActivelyScrolling)) {
        setState(() {});
      }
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
    ref.listen(readerSignalInputsProvider, (previous, next) {
      final window = _window;
      if (window != null &&
          _pdfOriginalMode &&
          isNativePdfBookAvailable(window)) {
        return;
      }
      _refreshAdaptiveWindowAfterMutation(
        force: previous == null || next == null,
      );
    });
    final palette = LingferAppTheme.paletteOf(context);
    final window = _window;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: LingferAppTheme.systemOverlayStyleFor(palette.kind),
      child: PopScope<Object?>(
        canPop: !_readingEvidence,
        onPopInvokedWithResult: (popped, result) {
          if (!popped && _readingEvidence) unawaited(_openPaper());
        },
        child: Scaffold(
          backgroundColor: palette.background,
          body: _isLoading
              ? const Center(child: CupertinoActivityIndicator())
              : (window == null || window.windowParagraphs.isEmpty)
              ? EmptyReaderFallback(
                  onBack: () => leaveReader(context),
                  onRetry: _loadInitial,
                  loadFailed: _loadFailed,
                )
              : _buildReaderBody(context, window),
        ),
      ),
    );
  }
}
