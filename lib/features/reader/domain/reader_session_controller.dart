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

export 'reader_adaptive_cache.dart' show ReaderWindowData;

part 'reader_window_loader.dart';

/// Domain controller handling chapter-window loading, gloss memoization,
/// scroll-stop DeepSeek contextual prefetching with anti-layout-shift (`Phase C1`),
/// and 1-second debounced reading progress persistence (`T2.5` & `T2.6`).
class ReaderSessionHelper {
  ReaderSessionHelper({
    required BooksDao booksDao,
    required ReaderDao readerDao,
    VocabDao? vocabDao,
    AiClient? aiClient,
  }) : _booksDao = booksDao,
       _readerDao = readerDao,
       _vocabDao = vocabDao,
       _aiClient = aiClient;

  final BooksDao _booksDao;
  final ReaderDao _readerDao;
  final VocabDao? _vocabDao;
  final AiClient? _aiClient;
  static const Uuid _uuid = Uuid();

  final ReaderAdaptiveGlossCache _adaptiveCache = ReaderAdaptiveGlossCache();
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
    await _adaptiveCache.refreshCurrentWindowSignals(
      vocabDao: _vocabDao,
      forceUpdateVisible: forceUpdateVisible,
    );
    _prefetchedParaIds.clear();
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

  String? prefetchedContextSense(String paragraphId, String lemma) {
    final key = lemma.toLowerCase().trim();
    return _activeContextualSenses[paragraphId]?[key] ??
        _deferredContextualSenses[paragraphId]?[key];
  }

  /// Promotes deferred contextual senses & releases frozen paragraph locks once
  /// paragraphs scroll off-screen (`C1` & `L3`).
  bool flushDeferredForOffscreenParagraphs(Set<String> currentlyVisibleIds) {
    _adaptiveCache.setVisibleParagraphIds(currentlyVisibleIds);
    if (_deferredContextualSenses.isEmpty) {
      return false;
    }
    var promoted = false;
    final toPromote = _deferredContextualSenses.keys
        .where((id) => !currentlyVisibleIds.contains(id))
        .toList();
    for (final paraId in toPromote) {
      final map = _deferredContextualSenses.remove(paraId);
      if (map != null) {
        _activeContextualSenses[paraId] = map;
        _adaptiveCache.glossCache.remove(paraId);
        promoted = true;
      }
    }
    return promoted;
  }

  /// Debounced `300ms` after scroll stops: prefetches contextual senses for
  /// visible paragraphs + next 2 paragraphs (`Phase C1`).
  void scheduleContextualPrefetch({
    required List<Paragraph> targetParagraphs,
    required Set<String> visibleParagraphIds,
    required VoidCallback onGlossesRefined,
  }) {
    final ai = _aiClient;
    if (ai == null) {
      return;
    }
    cancelPrefetch();
    final request = _prefetch = AiCancellation();
    final consent = ai.consentRevision.value;
    bool current() =>
        !_disposed &&
        !request.isCancelled &&
        consent == ai.consentRevision.value;
    _prefetchDebounce = Timer(const Duration(milliseconds: 300), () async {
      if (!current() || !(await ai.hasActiveEndpoint())) {
        return;
      }
      var anyAppliedVisibleOrAhead = false;
      for (final para in targetParagraphs) {
        if (!current()) break;
        if (_prefetchedParaIds.contains(para.id)) {
          continue;
        }
        if (!(await ai.hasActiveEndpoint()) || !current()) {
          break;
        }
        final cachedGlosses = _adaptiveCache.lookupCached(para.id);
        if (cachedGlosses == null) {
          continue;
        }
        final counts = <String, int>{};
        for (final token in RegExp(
          r"[a-zA-Z]+(?:['’-][a-zA-Z]+)*",
        ).allMatches(para.content)) {
          final lower = token.group(0)!.toLowerCase();
          counts[lower] = (counts[lower] ?? 0) + 1;
        }
        // A single lemma -> gloss map cannot distinguish multiple senses
        // on the same paragraph. Leave those words to the sentence request.
        final targetLemmas = cachedGlosses
            .where(
              (g) =>
                  g.kind == GlossKind.regular &&
                  (counts[g.surface.toLowerCase()] ?? 0) == 1,
            )
            .map((g) => g.lemma)
            .toSet()
            .toList();
        if (targetLemmas.isEmpty) {
          _prefetchedParaIds.add(para.id);
          continue;
        }

        _prefetchedParaIds.add(para.id);
        try {
          final senses = await ai.paragraphSense(
            paragraph: para.content,
            words: targetLemmas,
            cancellation: request,
          );
          if (!current()) {
            _prefetchedParaIds.remove(para.id);
            break;
          }
          if (senses.isEmpty) {
            continue;
          }
          final isVisible = visibleParagraphIds.contains(para.id);
          if (!isVisible ||
              isContextualWidthCompatible(cachedGlosses, senses)) {
            _activeContextualSenses[para.id] = senses;
            _adaptiveCache.glossCache[para.id] = applyContextualSenseOverrides(
              cachedGlosses,
              senses,
            );
            anyAppliedVisibleOrAhead = true;
          } else {
            // Defer width-changing updates on visible paragraphs to prevent layout jump.
            _deferredContextualSenses[para.id] = senses;
          }
        } catch (_) {
          _prefetchedParaIds.remove(para.id);
          // Preserve local glosses and wait for a later explicit action or scroll.
          break;
        }
      }
      if (anyAppliedVisibleOrAhead && !_disposed) {
        onGlossesRefined();
      }
    });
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

  /// Resolves visible + next 2 paragraphs from visible item indices (`Phase C1`).
  void triggerPrefetchForVisibleIndices({
    required ReaderWindowData window,
    required List<int> visibleIndices,
    required VoidCallback onGlossesRefined,
  }) {
    if (window.windowParagraphs.isEmpty) return;
    final sorted = List<int>.of(visibleIndices)..sort();
    final minIdx = sorted.isEmpty ? window.initialScrollIndex : sorted.first;
    final maxIdx = sorted.isEmpty
        ? (window.initialScrollIndex + 2)
        : sorted.last;
    final visibleIds = <String>{
      for (final idx in sorted)
        if (idx >= 0 && idx < window.windowParagraphs.length)
          window.windowParagraphs[idx].id,
    };
    if (flushDeferredForOffscreenParagraphs(visibleIds)) {
      onGlossesRefined();
    }
    final prefetchEnd = (maxIdx + 2).clamp(
      0,
      window.windowParagraphs.length - 1,
    );
    final targets = window.windowParagraphs.sublist(
      minIdx.clamp(0, prefetchEnd),
      prefetchEnd + 1,
    );
    scheduleContextualPrefetch(
      targetParagraphs: targets,
      visibleParagraphIds: visibleIds,
      onGlossesRefined: onGlossesRefined,
    );
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    unawaited(flushProgress());
    cancelPrefetch();
  }
}
