import 'dart:collection';
import 'dart:typed_data';

import '../../../core/db/app_database.dart';
import '../../../core/db/vocab_dao.dart';
import '../../importer/data/pdf_importer.dart';
import '../../importer/domain/pdf_page_layout.dart';
import '../../lexicon/domain/gloss_selector.dart';
import '../../lexicon/domain/lexicon_models.dart';
import 'pdf_page_queue.dart';
import 'pdf_source_anchor.dart';
import 'reading_signals.dart';

/// Annotated word overlay computed for a single native PDF page (`Phase F`).
class PdfWordOverlayItem {
  const PdfWordOverlayItem({
    required this.wordIndex,
    required this.box,
    required this.lemma,
    required this.shortZh,
    required this.kind,
    required this.priorityScore,
  });

  final int wordIndex;
  final PdfWordBox box;
  final String lemma;
  final String shortZh;
  final GlossKind kind;
  final int priorityScore;
}

/// Keeps rendered pages, word geometry and local study marks near the
/// viewport. Only the explicit word and passage sheets request online help.
class PdfPageGlossController {
  PdfPageGlossController({
    required this.pdfPath,
    required PdfImporter pdfImporter,
    required List<Paragraph> fallbackParagraphs,
    this.loadParagraphs,
    this.languageCode = 'en',
    VocabDao? vocabDao,
    ReadingSignalSource? signalSource,
  }) : _pdfImporter = pdfImporter,
       _fallbackParagraphs = fallbackParagraphs,
       _signals = ReadingSignals(vocabDao, source: signalSource);

  final String pdfPath;
  String languageCode;
  final PdfImporter _pdfImporter;
  final List<Paragraph> _fallbackParagraphs;
  final Future<List<Paragraph>> Function(int)? loadParagraphs;
  final Set<int> _failedBitmaps = {};
  int _layoutEpoch = 0;
  bool failedToRender(int page) => _failedBitmaps.contains(page);
  void retryPage(int page) => _failedBitmaps.remove(page);
  final ReadingSignals _signals;
  final _jobs = PdfPageQueue();
  (int, int)? _range;
  bool _rangeChanged = false;
  final _marks = <int, (Object, List<PdfWordOverlayItem>)>{};

  /// Pin the visible region (including the sliver cache) so tall windows
  /// showing many landscape slides don't continually evict each other.
  void setDisplayRange(int first, int last) {
    if (_range == (first, last)) return;
    _range = (first, last);
    _rangeChanged = true;
    _jobs.display(first, last);
    _trimCaches();
  }

  void _trimCaches() {
    bool outside(int p) => !_jobs.visible(p);
    while (_bitmapLru.length > 6) {
      final key = _bitmapLru.keys.where(outside).firstOrNull;
      if (key == null) break;
      _bitmapLru.remove(key);
    }
    while (_layoutCache.length > 12) {
      final key = _layoutCache.keys.where(outside).firstOrNull;
      if (key == null) break;
      _layoutCache.remove(key);
      _pageParagraphs.remove(key);
      _lastPageWord.remove(key);
      _marks.remove(key);
    }
  }

  static const double _renderWidthPx = 1560;

  final LinkedHashMap<int, Uint8List> _bitmapLru =
      LinkedHashMap<int, Uint8List>();
  final Map<int, PdfPageLayoutData> _layoutCache = <int, PdfPageLayoutData>{};
  List<PdfPageDimension> pageSizes = const <PdfPageDimension>[];
  bool _disposed = false;

  void dispose() {
    _disposed = true;
    _signals.dispose();
    _jobs.dispose();
    _marks.clear();
    _bitmapLru.clear();
    _layoutCache.clear();
    _pageParagraphs.clear();
    _lastPageWord.clear();
    _failedBitmaps.clear();
  }

  Future<void> initDocumentSizes() async {
    pageSizes = await _pdfImporter.getDocumentPageSizes(pdfPath);
  }

  Uint8List? cachedPagePng(int pageIndex) {
    final hit = _bitmapLru.remove(pageIndex);
    if (hit != null) {
      _bitmapLru[pageIndex] = hit;
    }
    return hit;
  }

  void updateLanguageCode(String nextCode) {
    if (languageCode == nextCode) return;
    languageCode = nextCode;
    _layoutEpoch++;
    _signals.clear();
    _jobs.resetLanguage();
    _marks.clear();
    _pageParagraphs.clear();
    _lastPageWord.clear();
    _layoutCache.clear();
  }

  PdfPageLayoutData? cachedPageLayout(int pageIndex) => _layoutCache[pageIndex];

  TappedWordContext buildTappedWordContext({
    required int pageIndex,
    required PdfPageLayoutData layout,
    required int wordIndex,
    required LexiconDataSource lexicon,
  }) {
    final box = layout.words[wordIndex];
    final resolved = resolveWordInLexicon(
      surface: box.surface,
      isSentenceStart:
          wordIndex == 0 || layout.words[wordIndex - 1].endsSentence,
      lexicon: lexicon,
    );
    final lemma = resolved?.lemma ?? box.surface.toLowerCase();
    final sentence = layout.extractSentenceForWord(wordIndex);
    final paragraph = resolvePdfSource(
      page: pageIndex,
      sentence: sentence,
      candidates: _pageParagraphs[pageIndex] ?? _fallbackParagraphs,
    );
    return TappedWordContext(
      surface: box.surface,
      lemma: lemma,
      sentence: sentence,
      paragraphId: paragraph?.id ?? 'pdf_page_$pageIndex',
      entry: resolved?.entry,
      suspectMerged: box.suspectMerged,
    );
  }

  final Map<int, List<Paragraph>> _pageParagraphs = {};
  final _lastPageWord = <int, (int, Paragraph)>{};

  Paragraph? paragraphModelForPage(int pageIndex, [double fraction = 0]) {
    final page = _pageParagraphs[pageIndex];
    if (page != null && page.isNotEmpty) {
      final layout = _layoutCache[pageIndex];
      if (page.length > 1 && layout != null && fraction > 0) {
        final i = layout.words.indexWhere(
          (w) => !w.isPageFurniture && w.y + w.h >= fraction,
        );
        if (i >= 0) {
          final cached = _lastPageWord[pageIndex];
          if (cached != null && cached.$1 == i) return cached.$2;
          final match = resolvePdfSource(
            page: pageIndex,
            sentence: layout.extractSentenceForWord(i),
            candidates: page,
          );
          final paragraph = match ?? page.first;
          _lastPageWord[pageIndex] = (i, paragraph);
          return paragraph;
        }
      }
      return page.first;
    }
    return _fallbackParagraphs
        .where((p) => p.sourcePdfPage == pageIndex)
        .firstOrNull;
  }

  Future<void> ensurePageLoaded(
    int pageIndex, {
    required void Function() onUpdated,
  }) async {
    if (_disposed || pageIndex < 0 || pageIndex >= pageSizes.length) return;

    if (!_failedBitmaps.contains(pageIndex) &&
        !_bitmapLru.containsKey(pageIndex)) {
      _jobs.schedule(pageIndex, () => _loadBitmap(pageIndex, onUpdated));
    }
    if (!_layoutCache.containsKey(pageIndex)) {
      final epoch = _layoutEpoch;
      _jobs.schedule(
        pageIndex,
        () => _loadLayout(pageIndex, epoch, onUpdated),
        layoutEpoch: epoch,
      );
    } else if (_rangeChanged && _jobs.visible(pageIndex)) {
      _rangeChanged = false;
      final changed = await refreshWindowSignals(
        centerPage: pageIndex,
        force: false,
      );
      if (!_disposed && changed) onUpdated();
    }
  }

  Future<void> _loadBitmap(int page, void Function() onUpdated) async {
    Uint8List? bytes;
    try {
      bytes = await _pdfImporter.renderPagePng(
        path: pdfPath,
        pageIndex: page,
        width: _renderWidthPx,
      );
    } catch (_) {
      // The slot offers an explicit page retry, including channel failures.
    }
    if (!_jobs.accepts(page)) return;
    if (bytes == null || bytes.isEmpty) {
      _failedBitmaps.add(page);
    } else {
      _bitmapLru[page] = bytes;
      _trimCaches();
    }
    onUpdated();
  }

  Future<void> _loadLayout(
    int page,
    int epoch,
    void Function() onUpdated,
  ) async {
    bool active() => epoch == _layoutEpoch && _jobs.accepts(page);
    PdfPageLayoutData layout;
    try {
      layout = await _pdfImporter.extractPageLayout(
        path: pdfPath,
        pageIndex: page,
        languageCode: languageCode,
      );
    } catch (_) {
      layout = PdfPageLayoutData(
        pageIndex: page,
        pageText: '',
        words: const [],
      );
    }
    if (!active()) return;
    try {
      final source = await loadParagraphs?.call(page);
      if (!active()) return;
      if (source != null && source.isNotEmpty) _pageParagraphs[page] = source;
    } catch (_) {
      // Losing the optional reflow anchor must not disable local word taps.
      if (!active()) return;
    }
    _layoutCache[page] = layout;
    _trimCaches();
    onUpdated();
    final changed = await refreshWindowSignals(centerPage: page, force: false);
    if (active() && changed) onUpdated();
  }

  /// Include all visible pages, including a viewport spanning multiple slides.
  /// A neighboring page finishing last must not evict signals still in view.
  Future<bool> refreshWindowSignals({int? centerPage, bool force = true}) {
    final pages =
        _layoutCache.keys
            .where(
              (page) =>
                  _jobs.visible(page) ||
                  (centerPage == null || (page - centerPage).abs() <= 1),
            )
            .toList()
          ..sort();
    return _signals.replace(
      pages.map((p) => _layoutCache[p]!.pageText),
      force: force,
    );
  }

  List<PdfWordOverlayItem> buildOverlaysForPage({
    required int pageIndex,
    required int userLevel,
    required GlossDensity density,
    required bool glossEnabled,
    required Set<String> knownLemmas,
    required Set<String> vocabLemmas,
    required LexiconDataSource lexicon,
    bool adaptiveEnabled = false,
    Set<String> personalBoostLemmas = const <String>{},
    Map<String, AdaptiveWordSignal>? profileSignals,
  }) {
    final layout = _layoutCache[pageIndex];
    if (layout == null || layout.words.isEmpty || languageCode != 'en') {
      return const <PdfWordOverlayItem>[];
    }
    final effectiveSignals = profileSignals ?? _signals.value;
    // Providers emit new sets and maps for each learning change. While
    // panning or zooming the same immutable inputs can reuse the plan.
    final inputs = (
      layout,
      userLevel,
      density,
      glossEnabled,
      adaptiveEnabled,
      lexicon,
      knownLemmas,
      vocabLemmas,
      personalBoostLemmas,
      effectiveSignals,
    );
    final hit = _marks[pageIndex];
    if (hit != null && hit.$1 == inputs) return hit.$2;

    final maxRegular =
        ((layout.words.length + density.wordsPerGloss - 1) ~/
                density.wordsPerGloss)
            .clamp(1, 32);
    final tokens = <GlossInputToken>[
      for (var i = 0; i < layout.words.length; i++)
        GlossInputToken(
          tokenIndex: i,
          start: i,
          end: i + 1,
          surface: layout.words[i].surface,
          isSentenceStart: i == 0,
        ),
    ];

    final planned = planAdaptiveGlossCandidates(
      tokens: tokens,
      userLevel: userLevel,
      density: density,
      knownLemmas: knownLemmas,
      vocabLemmas: vocabLemmas,
      lexicon: lexicon,
      isEnglishLanguage: languageCode == 'en',
      glossEnabled: glossEnabled,
      adaptiveEnabled: adaptiveEnabled,
      allowLearningUpgradeToShortGloss: glossEnabled,
      personalBoostLemmas: personalBoostLemmas,
      profileSignals: effectiveSignals,
      maxRegularOverride: maxRegular,
    );

    final result = planned
        .map(
          (c) => PdfWordOverlayItem(
            wordIndex: c.tokenIndex,
            box: layout.words[c.tokenIndex],
            lemma: c.lemma,
            shortZh: c.shortZh,
            kind: c.kind,
            priorityScore: c.priorityScore,
          ),
        )
        .toList(growable: false);
    _marks[pageIndex] = (inputs, result);
    return result;
  }
}
