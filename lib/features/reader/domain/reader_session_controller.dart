import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../../core/ai/ai_client.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/books_dao.dart';
import '../../../core/db/reader_dao.dart';
import '../../../core/db/vocab_dao.dart';
import '../../lexicon/domain/gloss_selector.dart';
import '../../lexicon/domain/lexicon_models.dart';
import 'reader_adaptive_cache.dart';
import 'reading_signals.dart';

export 'reader_adaptive_cache.dart' show ReaderWindowData;

part 'reader_window_loader.dart';
part 'reader_prefetch.dart';

/// Domain controller handling chapter-window loading, gloss memoization,
/// scroll-stop DeepSeek contextual prefetching with anti-layout-shift (`Phase C1`),
/// and 1-second debounced reading progress persistence (`T2.5` & `T2.6`).
class ReaderSessionHelper {
  ReaderSessionHelper({
    required BooksDao booksDao,
    required ReaderDao readerDao,
    VocabDao? vocabDao,
    AiClient? aiClient,
    ReadingSignalSource? signalSource,
  }) : _booksDao = booksDao,
       _readerDao = readerDao,
       _adaptiveCache = ReaderAdaptiveGlossCache(
         ReadingSignals(vocabDao, source: signalSource),
       ),
       _aiClient = aiClient;

  final BooksDao _booksDao;
  final ReaderDao _readerDao;
  final AiClient? _aiClient;
  static const Uuid _uuid = Uuid();

  final ReaderAdaptiveGlossCache _adaptiveCache;
  final Map<String, Map<String, String>> _activeContextualSenses =
      <String, Map<String, String>>{};
  final Map<String, Map<String, String>> _deferredContextualSenses =
      <String, Map<String, String>>{};
  final Set<String> _prefetchedParaIds = <String>{};

  Timer? _progressDebounce;
  Future<void> Function()? _pendingProgress;
  Future<void>? _saving;
  String? _lastPosition;
  Timer? _prefetchDebounce;
  AiCancellation? _prefetch;

  void cancelPrefetch() {
    _prefetchDebounce?.cancel();
    _prefetch?.cancel();
    _prefetch = null;
  }

  bool _disposed = false;

  Map<String, AdaptiveWordSignal> get windowAdaptiveSignals =>
      _adaptiveCache.windowSignals;

  void updateVisibleParagraphIds(Set<String> visibleIds) =>
      _adaptiveCache.setVisibleParagraphIds(visibleIds);

  void lockParagraphForLookup(String paragraphId) =>
      _adaptiveCache.lockParagraphStability(paragraphId);

  Future<void> refreshWindowAdaptiveSignals({
    bool forceUpdateVisible = false,
  }) async {
    if (_disposed) return;
    if (await _adaptiveCache.refreshCurrentWindowSignals(
      forceUpdateVisible: forceUpdateVisible,
    )) {
      _prefetchedParaIds.clear();
    }
  }

  List<WordGloss> glossesForParagraph({
    required Paragraph paragraph,
    required int userLevel,
    required GlossDensity density,
    required bool glossEnabled,
    required Set<String> knownLemmas,
    required Set<String> vocabLemmas,
    required LexiconDataSource lexicon,
    bool showInlineZh = true,
    bool adaptiveEnabled = false,
    Set<String> personalBoostLemmas = const <String>{},
    Map<String, AdaptiveWordSignal>? profileSignals,
  }) {
    final effectiveSignals = profileSignals ?? _adaptiveCache.windowSignals;
    if (_adaptiveCache.reconcileSignatures(
      lexicon: lexicon,
      userLevel: userLevel,
      density: density,
      glossEnabled: glossEnabled,
      showInlineZh: showInlineZh,
      adaptiveEnabled: adaptiveEnabled,
      knownLemmas: knownLemmas,
      vocabLemmas: vocabLemmas,
      personalBoostLemmas: personalBoostLemmas,
      effectiveSignals: effectiveSignals,
    )) {
      _prefetchedParaIds.clear();
    }
    final existing = _adaptiveCache.lookupCached(paragraph.id);
    if (existing != null) return existing;
    final chapterSeen = _adaptiveCache.chapterSeenByChapterId.putIfAbsent(
      paragraph.chapterId,
      () => <String>{},
    );
    final base = selectGlosses(
      paragraph: paragraph.content,
      userLevel: userLevel,
      density: density,
      glossEnabled: glossEnabled,
      adaptiveEnabled: adaptiveEnabled,
      allowLearningUpgradeToShortGloss: showInlineZh,
      knownLemmas: knownLemmas,
      vocabLemmas: vocabLemmas,
      lexicon: lexicon,
      chapterSeenLemmas: chapterSeen,
      personalBoostLemmas: personalBoostLemmas,
      profileSignals: effectiveSignals,
    );

    final ctxOverrides = _activeContextualSenses[paragraph.id];
    final resolved = ctxOverrides == null
        ? base
        : applyContextualSenseOverrides(base, ctxOverrides);
    _adaptiveCache.glossCache[paragraph.id] = resolved;
    return resolved;
  }

  void invalidateGlossCache({bool includeVisible = true}) {
    if (includeVisible) {
      _adaptiveCache.clearAll();
    } else {
      _adaptiveCache.invalidateOffscreenOnly();
    }
    _prefetchedParaIds.clear();
  }

  void scheduleProgressSave({
    required String bookId,
    required Paragraph topParagraph,
    required int totalBookParagraphs,
    int textOffset = 0,
    int? pdfPage,
    double? pdfFraction,
    double? progressPercent,
  }) {
    if (_disposed || topParagraph.bookId != bookId) return;
    final position =
        '$bookId:${topParagraph.id}:$textOffset:$pdfPage:$pdfFraction:$progressPercent';
    if (position == _lastPosition) return;
    _lastPosition = position;
    _pendingProgress = () => persistProgressImmediately(
      bookId: bookId,
      topParagraph: topParagraph,
      totalBookParagraphs: totalBookParagraphs,
      textOffset: textOffset,
      pdfPage: pdfPage,
      pdfFraction: pdfFraction,
      progressPercent: progressPercent,
    );
    _progressDebounce?.cancel();
    _progressDebounce = Timer(const Duration(seconds: 1), flushProgress);
  }

  /// Flush the latest pending write on background, route exit or mode switch.
  /// SQLite serializes updates. A failed write remains retryable until replaced.
  Future<void> flushProgress() {
    _progressDebounce?.cancel();
    final write = _pendingProgress;
    if (write == null) return _saving ?? Future<void>.value();
    _pendingProgress = null;
    final position = _lastPosition;
    Future<void> persist() async {
      try {
        await write();
      } catch (error) {
        if (!_disposed && position == _lastPosition) {
          _pendingProgress = write;
          _lastPosition = null;
        }
        debugPrint('Reading position save failed (${error.runtimeType})');
      }
    }

    return _saving = persist();
  }

  Future<void> persistProgressImmediately({
    required String bookId,
    required Paragraph topParagraph,
    required int totalBookParagraphs,
    int textOffset = 0,
    int? pdfPage,
    double? pdfFraction,
    double? progressPercent,
  }) {
    final pct =
        progressPercent ??
        (totalBookParagraphs <= 1
            ? 1.0
            : (topParagraph.index / (totalBookParagraphs - 1)).clamp(0.0, 1.0));
    return _booksDao.updateReadingProgress(
      bookId: bookId,
      paragraphId: topParagraph.id,
      progressPercent: pct,
      textOffset: textOffset.clamp(0, topParagraph.content.length),
      pdfPage: pdfPage,
      pdfFraction: pdfFraction,
      openedAt: DateTime.now(),
    );
  }

  Future<bool> toggleHighlight({
    required String bookId,
    required String paragraphId,
  }) {
    return _readerDao.toggleHighlight(
      id: _uuid.v4(),
      bookId: bookId,
      paragraphId: paragraphId,
      now: DateTime.now(),
    );
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _adaptiveCache.signals.dispose();
    unawaited(flushProgress());
    cancelPrefetch();
  }
}
