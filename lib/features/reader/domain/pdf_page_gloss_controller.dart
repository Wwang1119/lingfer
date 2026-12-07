import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import '../../../core/ai/ai_client.dart';
import '../../../core/db/app_database.dart';
import '../../importer/data/pdf_importer.dart';
import '../../importer/domain/pdf_page_layout.dart';
import '../../lexicon/domain/gloss_selector.dart';
import '../../lexicon/domain/lexicon_models.dart';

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
    this.languageCode = 'en',
    AiClient? aiClient,
  })  : _pdfImporter = pdfImporter,
        _fallbackParagraphs = fallbackParagraphs,
        _aiClient = aiClient;

  final String pdfPath;
  String languageCode;
  final PdfImporter _pdfImporter;
  final List<Paragraph> _fallbackParagraphs;
  final AiClient? _aiClient;

  static const int _maxCachedBitmaps = 6;
  static const double _renderWidthPx = 1560;

  final LinkedHashMap<int, Uint8List> _bitmapLru =
      LinkedHashMap<int, Uint8List>();
  final Set<int> _loadingBitmapPages = <int>{};
  final Map<int, PdfPageLayoutData> _layoutCache = <int, PdfPageLayoutData>{};
  final Set<int> _loadingLayoutPages = <int>{};
  final Map<int, Map<String, String>> _contextualPageSenses =
      <int, Map<String, String>>{};
  final Set<int> _prefetchedPages = <int>{};

  List<PdfPageDimension> pageSizes = const <PdfPageDimension>[];
  Timer? _prefetchDebounce;
  bool _disposed = false;

  void dispose() {
    _disposed = true;
    _prefetchDebounce?.cancel();
    _bitmapLru.clear();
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
    _layoutCache.clear();
    _loadingLayoutPages.clear();
    _contextualPageSenses.clear();
    _prefetchedPages.clear();
  }

  PdfPageLayoutData? cachedPageLayout(int pageIndex) => _layoutCache[pageIndex];

  /// First body paragraph on [pageIndex], skipping `isPageFurniture` & spanning headers (`V2.6 P0-5c` / `R18`).
  Future<PdfParagraphSelection?> paragraphHeadOfPage(int pageIndex) async {
    if (_disposed || pageIndex < 0 || pageIndex >= pageSizes.length) {
      return null;
    }
    final layout = _layoutCache[pageIndex] ??
        await _pdfImporter.extractPageLayout(
          path: pdfPath,
          pageIndex: pageIndex,
          languageCode: languageCode,
        );
    _layoutCache[pageIndex] = layout;
    return layout.extractFirstBodyParagraph();
  }

  /// Last body paragraph on [pageIndex], skipping `isPageFurniture` (`V2.6 P0-5c`).
  Future<PdfParagraphSelection?> paragraphTailOfPage(int pageIndex) async {
    if (_disposed || pageIndex < 0 || pageIndex >= pageSizes.length) {
      return null;
    }
    final layout = _layoutCache[pageIndex] ??
        await _pdfImporter.extractPageLayout(
          path: pdfPath,
          pageIndex: pageIndex,
          languageCode: languageCode,
        );
    _layoutCache[pageIndex] = layout;
    return layout.extractLastBodyParagraph();
  }

  String? prefetchedSenseForPage(int pageIndex, String lemma) {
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
    return TappedWordContext(
      surface: box.surface,
      lemma: lemma,
      sentence: layout.extractSentenceForWord(wordIndex),
      paragraphId: paragraphIdForPage(pageIndex),
      entry: lexicon.lookup(lemma) ?? lexicon.lookup(lower),
      suspectMerged: box.suspectMerged,
    );
  }

  /// Resolves a real SQLite `paragraphId` matching this PDF page so saved vocab
  /// entries support "跳回书中原文".
  String paragraphIdForPage(int pageIndex) {
    if (_fallbackParagraphs.isEmpty) return 'pdf_page_$pageIndex';
    final totalPages = pageSizes.isEmpty ? 1 : pageSizes.length;
    final ratio = totalPages <= 1 ? 0.0 : pageIndex / (totalPages - 1);
    final idx = (ratio * (_fallbackParagraphs.length - 1))
        .round()
        .clamp(0, _fallbackParagraphs.length - 1);
    return _fallbackParagraphs[idx].id;
  }

  Paragraph? paragraphModelForPage(int pageIndex) {
    if (_fallbackParagraphs.isEmpty) return null;
    final totalPages = pageSizes.isEmpty ? 1 : pageSizes.length;
    final ratio = totalPages <= 1 ? 0.0 : pageIndex / (totalPages - 1);
    final idx = (ratio * (_fallbackParagraphs.length - 1))
        .round()
        .clamp(0, _fallbackParagraphs.length - 1);
    return _fallbackParagraphs[idx];
  }

  Future<void> ensurePageLoaded(
    int pageIndex, {
    required void Function() onUpdated,
  }) async {
    if (_disposed || pageIndex < 0 || pageIndex >= pageSizes.length) return;

    if (!_bitmapLru.containsKey(pageIndex) &&
        !_loadingBitmapPages.contains(pageIndex)) {
      _loadingBitmapPages.add(pageIndex);
      unawaited(() async {
        final bytes = await _pdfImporter.renderPagePng(
          path: pdfPath,
          pageIndex: pageIndex,
          width: _renderWidthPx,
        );
        _loadingBitmapPages.remove(pageIndex);
        if (_disposed || bytes == null) return;
        if (_bitmapLru.length >= _maxCachedBitmaps) {
          _bitmapLru.remove(_bitmapLru.keys.first);
        }
        _bitmapLru[pageIndex] = bytes;
        onUpdated();
      }());
    }

    if (!_layoutCache.containsKey(pageIndex) &&
        !_loadingLayoutPages.contains(pageIndex)) {
      _loadingLayoutPages.add(pageIndex);
      unawaited(() async {
        final layout = await _pdfImporter.extractPageLayout(
          path: pdfPath,
          pageIndex: pageIndex,
          languageCode: languageCode,
        );
        _loadingLayoutPages.remove(pageIndex);
        if (_disposed) return;
        _layoutCache[pageIndex] = layout;
        onUpdated();
      }());
    }
  }

  List<PdfWordOverlayItem> buildOverlaysForPage({
    required int pageIndex,
    required int userLevel,
    required GlossDensity density,
    required bool glossEnabled,
    required Set<String> knownLemmas,
    required Set<String> vocabLemmas,
    required LexiconDataSource lexicon,
  }) {
    final layout = _layoutCache[pageIndex];
    if (layout == null || layout.words.isEmpty || languageCode != 'en') {
      return const <PdfWordOverlayItem>[];
    }
    final contextual = _contextualPageSenses[pageIndex];
    final maxRegular =
        ((layout.words.length + density.wordsPerGloss - 1) ~/
                density.wordsPerGloss)
            .clamp(1, 32);

    final revisits = <PdfWordOverlayItem>[];
    final regularCandidates = <PdfWordOverlayItem>[];
    final seenLemmas = <String>{};

    for (var i = 0; i < layout.words.length; i++) {
      final box = layout.words[i];
      final lower = box.surface.toLowerCase();
      if (lower.length < 3) continue;
      final resolved = resolveWordInLexicon(
        surface: box.surface,
        isSentenceStart: i == 0,
        lexicon: lexicon,
      );
      final lemma = (resolved?.lemma ?? lexicon.lemmaOf(lower) ?? lower)
          .toLowerCase();
      if (knownLemmas.contains(lemma)) continue;

      final entry = resolved?.entry ?? lexicon.lookup(lemma);
      final rawShort =
          (contextual?[lemma] ?? entry?.shortZh ?? '').trim();

      if (vocabLemmas.contains(lemma)) {
        revisits.add(
          PdfWordOverlayItem(
            wordIndex: i,
            box: box,
            lemma: lemma,
            shortZh: rawShort,
            kind: GlossKind.revisit,
            priorityScore: 100000000,
          ),
        );
        continue;
      }

      if (!glossEnabled ||
          entry == null ||
          entry.level <= userLevel ||
          lexicon.stopwords.contains(lemma) ||
          seenLemmas.contains(lemma) ||
          rawShort.isEmpty) {
        continue;
      }
      seenLemmas.add(lemma);
      final rarity = entry.frq <= 0 ? 70000 : entry.frq;
      regularCandidates.add(
        PdfWordOverlayItem(
          wordIndex: i,
          box: box,
          lemma: lemma,
          shortZh: rawShort,
          kind: GlossKind.regular,
          priorityScore: entry.level * 1000000 + rarity,
        ),
      );
    }

    regularCandidates.sort((a, b) => b.priorityScore.compareTo(a.priorityScore));
    final keptRegular = regularCandidates.take(maxRegular).toList()
      ..sort((a, b) => a.wordIndex.compareTo(b.wordIndex));

    return <PdfWordOverlayItem>[...revisits, ...keptRegular];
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
  }) {
    if (!glossEnabled || _aiClient == null || _disposed) return;
    _prefetchDebounce?.cancel();
    _prefetchDebounce = Timer(const Duration(milliseconds: 350), () async {
      if (_disposed || !(await _aiClient.hasActiveEndpoint())) return;
      for (final p in <int>[currentPage, currentPage + 1]) {
        if (_disposed || p < 0 || p >= pageSizes.length) continue;
        if (_prefetchedPages.contains(p)) continue;
        final layout = _layoutCache[p];
        if (layout == null || layout.pageText.trim().isEmpty) continue;

        final overlays = buildOverlaysForPage(
          pageIndex: p,
          userLevel: userLevel,
          density: density,
          glossEnabled: true,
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
