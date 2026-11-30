import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
// Theme and text extraction live in the already-locked Syncfusion 33.1.45
// packages. They stay transitive so this probe does not move the viewer pin.
// ignore: depend_on_referenced_packages
import 'package:syncfusion_flutter_core/theme.dart';
// ignore: depend_on_referenced_packages
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';

import 'pdf_host_lifecycle.dart';
import 'pdf_observation_chrome.dart';
import 'pdf_probe_models.dart';
import 'pdf_probe_session.dart';
import 'syncfusion_selection_snapshot.dart';

const String syntheticProbeAsset = 'assets/probe/synthetic_probe.pdf';

/// The isolated probe scrolls one continuous document. A change in the
/// controller's current page is then just which page is dominant.
const PdfPageLayoutMode probePageLayoutMode = PdfPageLayoutMode.continuous;

class PdfObservationApp extends StatelessWidget {
  const PdfObservationApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: pdfObservationTheme(),
      builder: (context, child) {
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: pdfObservationOverlay,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: const PdfObservationHost(),
    );
  }
}

class PdfObservationHost extends StatefulWidget {
  const PdfObservationHost({super.key});

  @override
  State<PdfObservationHost> createState() => _PdfObservationHostState();
}

class _PdfObservationHostState extends State<PdfObservationHost>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  final PdfViewerController _controller = PdfViewerController();
  final GlobalKey<SfPdfViewerState> _viewerKey = GlobalKey();
  final GlobalKey _viewerBoxKey = GlobalKey();
  final PdfProbeSession _session = PdfProbeSession();
  final ValueNotifier<String?> _readback = ValueNotifier<String?>(null);
  final ValueNotifier<int> _scrollTick = ValueNotifier<int>(0);
  late final Listenable _chromeListenable = Listenable.merge([
    _session,
    _readback,
    _scrollTick,
  ]);
  final Map<int, Size> _pageSizes = <int, Size>{};
  final List<ProbeGlyphLine> _glyphLines = <ProbeGlyphLine>[];
  String? _fingerprint;
  String? _loadError;
  Rect? _selectionRegion;
  List<ProbeGlyphLine>? _sentenceLines;
  Size _screen = const Size(400, 800);
  String? _lastForwardedSelectionText;
  bool _keepSentenceOnNextClear = false;
  int _selectionEpoch = 0;
  Ticker? _scrollTicker;
  Offset _trackedOffset = Offset.zero;
  double _trackedZoom = 1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _screen = MediaQuery.sizeOf(context);
  }

  @override
  void initState() {
    super.initState();
    _scrollTicker = createTicker(_onScrollTick);
    WidgetsBinding.instance.addObserver(this);
    _loadFingerprint();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scrollTicker?.dispose();
    _readback.dispose();
    _scrollTick.dispose();
    _session.dispose();
    super.dispose();
  }

  void _onScrollTick(Duration _) {
    final offset = _controller.scrollOffset;
    final zoom = _controller.zoomLevel;
    if (offset == _trackedOffset && zoom == _trackedZoom) return;
    _trackedOffset = offset;
    _trackedZoom = zoom;
    _scrollTick.value += 1;
  }

  void _syncSentenceTicker() {
    final ticker = _scrollTicker;
    if (ticker == null) return;
    final show = _sentenceLines != null || _selectionRegion != null;
    if (show && !ticker.isActive) ticker.start();
    if (!show && ticker.isActive) ticker.stop();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _applySignal(PdfHostSignal.background);
    } else if (state == AppLifecycleState.resumed) {
      _applySignal(PdfHostSignal.foreground);
    }
  }

  @override
  void didChangeMetrics() {
    if (!mounted) return;
    final size = MediaQuery.sizeOf(context);
    final next = size.width > size.height
        ? PdfOrientation.landscape
        : PdfOrientation.portrait;
    final previous = _screen.width > _screen.height
        ? PdfOrientation.landscape
        : PdfOrientation.portrait;
    final changed = size != _screen || next != previous;
    _screen = size;
    if (changed) _selectionRegion = null;
    if (changed &&
        (_session.leaveRecord != null || _session.reopenVerdict != null)) {
      _applySignal(PdfHostSignal.metricsChanged);
    }
  }

  void _applySignal(PdfHostSignal signal) {
    final effect = applyPdfHostSignal(
      session: _session,
      signal: signal,
      current: _viewport(),
      applyOffset: (plan) {
        _controller.zoomLevel = plan.initialZoomLevel;
        _controller.jumpTo(
          xOffset: plan.initialScrollX,
          yOffset: plan.initialScrollY,
        );
      },
    );
    _readback.value = effect.note;
  }

  Future<void> _loadFingerprint() async {
    try {
      final data = await rootBundle.load(syntheticProbeAsset);
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      if (!mounted) return;
      setState(() => _fingerprint = fingerprintBytes(bytes));
    } catch (error) {
      if (!mounted) return;
      setState(() => _loadError = '测试 PDF 没有载入');
    }
  }

  PdfViewport _viewport() {
    final zoom = _controller.zoomLevel;
    final offset = _controller.scrollOffset;
    return PdfViewport(
      zoom: zoom,
      scrollX: offset.dx,
      scrollY: offset.dy,
      width: _screen.width,
      height: _screen.height,
      orientation: _screen.width > _screen.height
          ? PdfOrientation.landscape
          : PdfOrientation.portrait,
    );
  }

  void _onSelection(PdfTextSelectionChangedDetails details) {
    if (!mounted) return;
    final snapshot = snapshotPublicSelection(
      selectedText: details.selectedText,
      globalSelectedRegion: details.globalSelectedRegion,
      readControllerPageNumber: () => _controller.pageNumber,
      readLinesNow: () =>
          _viewerKey.currentState?.getSelectedTextLines() ??
          const <PdfTextLine>[],
      pageSizesByReportedPage: _pageSizes,
      fileHash: _fingerprint,
    );
    if (snapshot.isUntaggedClear) {
      if (_keepSentenceOnNextClear) {
        // Our own clear of the native word highlight. The sentence wash stays.
        _keepSentenceOnNextClear = false;
      } else {
        _sentenceLines = null;
        _selectionRegion = null;
        _syncSentenceTicker();
      }
      _session.onCallback(snapshot, viewportNow: _viewport());
      _session.applyPending();
      return;
    }
    // A viewer clear (for example during zoom) must not forget the last
    // text: the SDK often re-fires the same selection afterwards, and that
    // is not a new attempt. The page-local rect is only for keeping the
    // status card off the sentence.
    final nextRegion = selectionInPageSpace(
      globalSelection: snapshot.globalSelectedRegion,
      pageOrigin: _pageOrigin(),
    );
    final regionChanged = nextRegion != _selectionRegion;
    _selectionRegion = nextRegion;
    if (snapshot.selectedText != null &&
        snapshot.selectedText == _lastForwardedSelectionText) {
      if (regionChanged) setState(() {});
      return;
    }
    _lastForwardedSelectionText = snapshot.selectedText;
    _sentenceLines = _sentenceFor(snapshot.selectedText, nextRegion);
    _syncSentenceTicker();
    _session.onCallback(snapshot, viewportNow: _viewport());
    _session.applyPending();
    // Syncfusion's long-press selects one word and draws its handles from
    // the bottom of that word. On this probe's line spacing those handles
    // land on the next line. Drop the native chrome and paint the sentence.
    if (_sentenceLines != null || nextRegion != null) {
      _scheduleNativeClear();
    }
  }

  List<ProbeGlyphLine>? _sentenceFor(String? selectedText, Rect? selection) {
    final pageNumber = _controller.pageNumber;
    final sentence = sentenceForSelection(
      selectedText: selectedText,
      lines: _glyphLines,
      preferredPageIndex: pageNumber >= 1 ? pageNumber - 1 : null,
      selectionInPage: selection,
      toLocal: _lineToLocal,
    );
    if (sentence == null || sentence.lines.isEmpty) return null;
    return sentence.lines;
  }

  void _scheduleNativeClear() {
    final epoch = ++_selectionEpoch;
    _keepSentenceOnNextClear = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || epoch != _selectionEpoch) return;
      _controller.clearSelection();
    });
  }

  void _onLoaded(PdfDocumentLoadedDetails details) {
    final document = details.document;
    final next = <int, Size>{};
    for (var index = 0; index < document.pages.count; index += 1) {
      next[index + 1] = document.pages[index].size;
    }
    final extracted = PdfTextExtractor(details.document).extractTextLines();
    setState(() {
      _pageSizes
        ..clear()
        ..addAll(next);
      _glyphLines
        ..clear()
        ..addAll(
          extracted.map(
            (line) => ProbeGlyphLine(
              pageIndex: line.pageIndex,
              text: line.text,
              bounds: line.bounds,
            ),
          ),
        );
    });
  }

  bool _leave() {
    final viewport = _viewport();
    if (!viewport.isLegal) {
      _readback.value = '当前视野不是有限正值，没有生成恢复计划';
      return false;
    }
    _session.leave(viewport);
    _session.dropDisplayedVerdict();
    _readback.value = null;
    return true;
  }

  Offset _pageOrigin() {
    final box = _viewerBoxKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize || !box.attached) return Offset.zero;
    return box.localToGlobal(Offset.zero);
  }

  Size _viewerSize() {
    final box = _viewerBoxKey.currentContext?.findRenderObject();
    if (box is RenderBox && box.hasSize) return box.size;
    return _screen;
  }

  Rect _lineToLocal(ProbeGlyphLine line) {
    final pageSize = _pageSizes[line.pageIndex + 1];
    if (pageSize == null) return Rect.zero;
    final offset = _controller.scrollOffset;
    return viewerLocalRectForPdfBounds(
      pdfBounds: line.bounds,
      pageIndex: line.pageIndex,
      pdfPageSize: pageSize,
      viewportWidth: _viewerSize().width,
      zoom: _controller.zoomLevel,
      scrollX: offset.dx,
      scrollY: offset.dy,
    );
  }

  List<Rect> _selectionWashes() {
    final sentence = _sentenceLines;
    if (sentence != null && sentence.isNotEmpty) {
      final rects = <Rect>[];
      for (final line in sentence) {
        final rect = _lineToLocal(line);
        if (rect.height > 0) rects.add(rect);
      }
      return rects;
    }
    final region = _selectionRegion;
    if (region == null || region.height <= 0) return const <Rect>[];
    return <Rect>[region];
  }

  void _reopenTrajectory() {
    final effect = decideManualReopen(session: _session, current: _viewport());
    if (!effect.hadLeave) return;
    if (effect.appliedOffset && effect.plan != null) {
      final plan = effect.plan!;
      _controller.zoomLevel = plan.initialZoomLevel;
      _controller.jumpTo(
        xOffset: plan.initialScrollX,
        yOffset: plan.initialScrollY,
      );
      final read = _viewport();
      final verdictText = displayVerdictLabel(effect.verdict);
      _readback.value =
          '重开读回 zoom ${read.zoom} x ${read.scrollX} y ${read.scrollY}'
          '${verdictText == null ? '' : '，$verdictText'}';
      return;
    }
    _readback.value = effect.note;
  }

  void _dismiss() {
    _lastForwardedSelectionText = null;
    _selectionRegion = null;
    _sentenceLines = null;
    _keepSentenceOnNextClear = false;
    _selectionEpoch += 1;
    _syncSentenceTicker();
    _readback.value = null;
    _session.dismissAnchor();
  }

  Future<void> _openRecord() {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: PdfReadingPalette.paper,
      barrierColor: const Color(0x332C2824),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) {
        return AnimatedBuilder(
          animation: _chromeListenable,
          builder: (context, _) {
            return PdfObservationRecordSheet(
              fingerprint: _fingerprint,
              controllerPageNumber: _controller.pageNumber,
              decision: _session.decision,
              verdict: _session.reopenVerdict,
              note: _readback.value,
              leave: _session.leaveRecord?.viewport,
              onLeave: () {
                if (_leave() && sheetContext.mounted) {
                  Navigator.of(sheetContext).pop();
                }
              },
              onReopen: () {
                final hadLeave = _session.leaveRecord != null;
                _reopenTrajectory();
                if (hadLeave && sheetContext.mounted) {
                  Navigator.of(sheetContext).pop();
                }
              },
              onDismiss: () {
                _dismiss();
                if (sheetContext.mounted) Navigator.of(sheetContext).pop();
              },
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PdfReadingPalette.paper,
      body: SafeArea(
        child: AnimatedBuilder(
          animation: _chromeListenable,
          builder: (context, _) {
            final status = composePdfReadingStatus(
              decision: _session.decision,
              verdict: _session.reopenVerdict,
              note: _readback.value,
            );
            final washes = _selectionWashes();
            final chrome = selectionChromeFor(lineRects: washes);
            final selection = chrome == null
                ? _selectionRegion
                : unionRects(chrome.washes);
            return PdfReadingSurface(
              page: KeyedSubtree(key: _viewerBoxKey, child: _viewer()),
              status: status,
              selectionInPage: selection,
              selectionWash: chrome == null
                  ? null
                  : PdfSentenceWash(chrome: chrome),
              onFinish: _dismiss,
              onOpenRecord: _openRecord,
            );
          },
        ),
      ),
    );
  }

  Widget _viewer() {
    if (_loadError != null) {
      return Center(
        child: Text(
          _loadError!,
          style: const TextStyle(
            color: PdfReadingPalette.quiet,
            fontSize: 15,
            height: 1.5,
          ),
        ),
      );
    }
    return SfPdfViewerTheme(
      data: const SfPdfViewerThemeData(
        backgroundColor: PdfReadingPalette.paper,
        progressBarColor: PdfReadingPalette.handle,
      ),
      child: SfPdfViewer.asset(
        syntheticProbeAsset,
        key: _viewerKey,
        controller: _controller,
        enableTextSelection: true,
        canShowScrollHead: false,
        canShowScrollStatus: false,
        canShowPaginationDialog: false,
        canShowTextSelectionMenu: false,
        pageLayoutMode: probePageLayoutMode,
        pageSpacing: 0,
        onTextSelectionChanged: _onSelection,
        onDocumentLoaded: _onLoaded,
        onPageChanged: (_) {
          if (_session.leaveRecord == null && _session.reopenVerdict == null) {
            return;
          }
          final effect = noteViewerPageObservation(
            session: _session,
            continuousLayout:
                probePageLayoutMode == PdfPageLayoutMode.continuous,
            current: _viewport(),
          );
          if (effect != null) _readback.value = effect.note;
        },
      ),
    );
  }
}

String fingerprintBytes(List<int> bytes) {
  var hash = 0xcbf29ce484222325;
  for (final byte in bytes) {
    hash ^= byte;
    hash = (hash * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
  }
  return hash.toRadixString(16).padLeft(16, '0');
}
