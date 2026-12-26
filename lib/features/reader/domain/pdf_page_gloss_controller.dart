import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import '../../../core/ai/ai_client.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/vocab_dao.dart';
import '../../importer/data/pdf_importer.dart';
import '../../importer/domain/pdf_page_layout.dart';
import '../../lexicon/domain/gloss_selector.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../../vocab/domain/vocab_profile_explainer.dart';
import 'pdf_source_anchor.dart';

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

/// Manages bounded LRU page raster caching, word coordinate extraction,
/// ultra-syllabus grading, and DeepSeek `paragraph_sense` prefetching for
/// native layout PDF reading (`Phase F`).
class PdfPageGlossController {
  PdfPageGlossController({
    required this.pdfPath,
    required PdfImporter pdfImporter,
    required List<Paragraph> fallbackParagraphs,
    this.loadParagraphs,
    this.languageCode = 'en',
    VocabDao? vocabDao,
    AiClient? aiClient,
  }) : _pdfImporter = pdfImporter,
       _fallbackParagraphs = fallbackParagraphs,
       _vocabDao = vocabDao,
       _aiClient = aiClient;

  final String pdfPath;
  String languageCode;
  final PdfImporter _pdfImporter;
  final List<Paragraph> _fallbackParagraphs;
  final Future<List<Paragraph>> Function(int)? loadParagraphs;
  final Set<int> _failedBitmaps = {};
  int _layoutEpoch = 0, _profileEpoch = 0;
  bool failedToRender(int page) => _failedBitmaps.contains(page);
  void retryPage(int page) => _failedBitmaps.remove(page);
  final VocabDao? _vocabDao;
  final AiClient? _aiClient;

  int _visibleFirst = -1, _visibleLast = -1;

  /// Pin the visible region (including the sliver cache) so tall windows
  /// showing many landscape slides don't continually evict each other.
  void setDisplayRange(int first, int last) {
    if (_visibleFirst == first && _visibleLast == last) return;
    _visibleFirst = first;
    _visibleLast = last;
    _trimCaches();
  }

  void _trimCaches() {
    bool outside(int p) => p < _visibleFirst || p > _visibleLast;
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
      _contextualPageSenses.remove(key);
      _prefetchedPages.remove(key);
    }
  }

  static const double _renderWidthPx = 1560;

  final LinkedHashMap<int, Uint8List> _bitmapLru =
      LinkedHashMap<int, Uint8List>();
  final Set<int> _loadingBitmapPages = <int>{};
  final Map<int, PdfPageLayoutData> _layoutCache = <int, PdfPageLayoutData>{};
  final Set<int> _loadingLayoutPages = <int>{};
  final Map<int, Map<String, String>> _contextualPageSenses =
      <int, Map<String, String>>{};
  final Set<int> _prefetchedPages = <int>{};
  Map<String, AdaptiveWordSignal> _windowSignals =
      const <String, AdaptiveWordSignal>{};
  String _lastRuleAndProfileSig = '';

  List<PdfPageDimension> pageSizes = const <PdfPageDimension>[];
  Timer? _prefetchDebounce;
  bool _disposed = false;

  void dispose() {
    _disposed = true;
    _prefetchDebounce?.cancel();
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
    _profileEpoch++;
    _prefetchDebounce?.cancel();
    _windowSignals = const {};
    _pageParagraphs.clear();
    _lastPageWord.clear();
    _layoutCache.clear();
    _loadingLayoutPages.clear();
    _contextualPageSenses.clear();
    _prefetchedPages.clear();
  }

  PdfPageLayoutData? cachedPageLayout(int pageIndex) => _layoutCache[pageIndex];

  String? prefetchedSenseForPage(int pageIndex, String lemma) {
    // A page-level dictionary cannot distinguish two senses of the same word.
    final layout = _layoutCache[pageIndex];
    if (layout == null ||
        layout.words
                .where(
                  (box) => box.surface.toLowerCase() == lemma.toLowerCase(),
                )
                .length !=
            1) {
      return null;
    }
    return _contextualPageSenses[pageIndex]?[lemma.toLowerCase()];
  }

  TappedWordContext buildTappedWordContext({
    required int pageIndex,
    required PdfPageLayoutData layout,
    required int wordIndex,
    required LexiconDataSource lexicon,
  }) {
    final box = layout.words[wordIndex];
    final lower = box.surface.toLowerCase();
    final lemma = (lexicon.lemmaOf(lower) ?? lower).toLowerCase();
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
      entry: lexicon.lookup(lemma) ?? lexicon.lookup(lower),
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
        !_bitmapLru.containsKey(pageIndex) &&
        !_loadingBitmapPages.contains(pageIndex)) {
      _loadingBitmapPages.add(pageIndex);
      unawaited(() async {
        try {
          final bytes = await _pdfImporter.renderPagePng(
            path: pdfPath,
            pageIndex: pageIndex,
            width: _renderWidthPx,
          );
          if (_disposed) return;
          if (bytes == null || bytes.isEmpty) {
            _failedBitmaps.add(pageIndex);
          } else {
            _bitmapLru[pageIndex] = bytes;
            _trimCaches();
          }
        } catch (_) {
          if (_disposed) return;
          _failedBitmaps.add(pageIndex);
        } finally {
          _loadingBitmapPages.remove(pageIndex);
        }
        onUpdated();
      }());
    }

    if (!_layoutCache.containsKey(pageIndex) &&
        !_loadingLayoutPages.contains(pageIndex)) {
      _loadingLayoutPages.add(pageIndex);
      unawaited(() async {
        final epoch = _layoutEpoch;
        try {
          final layout = await _pdfImporter.extractPageLayout(
            path: pdfPath,
            pageIndex: pageIndex,
            languageCode: languageCode,
          );
          if (_disposed || epoch != _layoutEpoch) return;
          final source = await loadParagraphs?.call(pageIndex);
          if (_disposed || epoch != _layoutEpoch) return;
          if (source != null && source.isNotEmpty) {
            _pageParagraphs[pageIndex] = source;
          }
          _layoutCache[pageIndex] = layout;
          _trimCaches();
          await refreshWindowSignals(centerPage: pageIndex);
        } catch (_) {
          if (_disposed || epoch != _layoutEpoch) return;
          _layoutCache.putIfAbsent(
            pageIndex,
            () => PdfPageLayoutData(
              pageIndex: pageIndex,
              pageText: '',
              words: const [],
            ),
          );
          _trimCaches();
        } finally {
          if (epoch == _layoutEpoch) _loadingLayoutPages.remove(pageIndex);
        }
        if (!_disposed && epoch == _layoutEpoch) onUpdated();
      }());
    }
  }

  /// Batch-loads [AdaptiveWordSignal] records for the active PDF page window
  /// (`[centerPage - 1 .. centerPage + 2]`) in a single SQLite query (`L3`).
  Future<void> refreshWindowSignals({int? centerPage}) async {
    final dao = _vocabDao;
    if (dao == null || _layoutCache.isEmpty) return;
    final pages = centerPage == null
        ? _layoutCache.keys
        : <int>[
            centerPage - 1,
            centerPage,
            centerPage + 1,
            centerPage + 2,
          ].where(_layoutCache.containsKey);
    final texts = pages.map((p) => _layoutCache[p]!.pageText);
    final candidates = extractWindowCandidateLemmasFromTexts(texts);
    if (candidates.isEmpty) return;
    final epoch = ++_profileEpoch;
    final next = await dao.getAdaptiveSignalsForLemmasBatch(candidates);
    if (_disposed || epoch != _profileEpoch) return;
    _windowSignals = next;
    invalidateAdaptiveCaches();
  }

  void invalidateAdaptiveCaches() {
    _prefetchedPages.clear();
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
    final effectiveSignals = profileSignals ?? _windowSignals;
    final sig =
        '$kVocabProfileRuleVersion:$userLevel:${density.name}:'
        '$glossEnabled:$adaptiveEnabled:'
        '${Object.hashAllUnordered(knownLemmas)}:'
        '${Object.hashAllUnordered(vocabLemmas)}:'
        '${Object.hashAllUnordered(personalBoostLemmas)}:'
        '${Object.hashAllUnordered(effectiveSignals.values.map((s) => s.signatureHash))}';
    if (sig != _lastRuleAndProfileSig) {
      _lastRuleAndProfileSig = sig;
      _prefetchedPages.clear();
    }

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
      adaptiveEnabled: adaptiveEnabled || personalBoostLemmas.isNotEmpty,
      allowLearningUpgradeToShortGloss: glossEnabled,
      personalBoostLemmas: personalBoostLemmas,
      profileSignals: effectiveSignals,
      contextualShortZh: _contextualPageSenses[pageIndex],
      maxRegularOverride: maxRegular,
    );

    return planned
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
  }

  void schedulePrefetchAroundPage({
    required int currentPage,
    required int userLevel,
    required GlossDensity density,
    required bool glossEnabled,
    required Set<String> knownLemmas,
    required Set<String> vocabLemmas,
    required LexiconDataSource lexicon,
    required void Function() onUpdated,
    bool adaptiveEnabled = false,
  }) {
    if (!glossEnabled || _aiClient == null || _disposed) return;
    _prefetchDebounce?.cancel();
    _prefetchDebounce = Timer(const Duration(milliseconds: 350), () async {
      if (_disposed || !(await _aiClient.hasActiveEndpoint())) return;
      for (final p in <int>[currentPage, currentPage + 1]) {
        if (_disposed || p < 0 || p >= pageSizes.length) continue;
        if (!(await _aiClient.hasActiveEndpoint())) break;
        if (_prefetchedPages.contains(p)) continue;
        final layout = _layoutCache[p];
        if (layout == null || layout.pageText.trim().isEmpty) continue;

        final overlays = buildOverlaysForPage(
          pageIndex: p,
          userLevel: userLevel,
          density: density,
          glossEnabled: true,
          adaptiveEnabled: adaptiveEnabled,
          knownLemmas: knownLemmas,
          vocabLemmas: vocabLemmas,
          lexicon: lexicon,
        );
        final targetLemmas = overlays
            .map((o) => o.lemma)
            .toSet()
            .take(12)
            .toList(growable: false);
        _prefetchedPages.add(p);
        if (targetLemmas.isEmpty) continue;

        final excerpt = layout.pageText.length > 1600
            ? layout.pageText.substring(0, 1600)
            : layout.pageText;
        try {
          final refined = await _aiClient.paragraphSense(
            paragraph: excerpt,
            words: targetLemmas,
          );
          if (_disposed || refined.isEmpty) continue;
          _contextualPageSenses[p] = refined;
          onUpdated();
        } catch (_) {
          // Offline or rate-limited: silently retain dictionary glosses.
        }
      }
    });
  }
}
