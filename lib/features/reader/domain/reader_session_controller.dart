import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../../core/ai/ai_client.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/books_dao.dart';
import '../../../core/db/reader_dao.dart';
import '../../lexicon/domain/gloss_selector.dart';
import '../../lexicon/domain/lexicon_models.dart';

@immutable
class ReaderWindowData {
  const ReaderWindowData({
    required this.book,
    required this.chapters,
    required this.activeChapterIndex,
    required this.windowParagraphs,
    required this.totalBookParagraphs,
    this.initialScrollIndex = 0,
  });

  final Book book;
  final List<Chapter> chapters;
  final int activeChapterIndex;
  final List<Paragraph> windowParagraphs;
  final int totalBookParagraphs;
  final int initialScrollIndex;

  ReaderWindowData copyWithBook(Book nextBook) => ReaderWindowData(
        book: nextBook, chapters: chapters, activeChapterIndex: activeChapterIndex,
        windowParagraphs: windowParagraphs, totalBookParagraphs: totalBookParagraphs,
        initialScrollIndex: initialScrollIndex,
      );
}

/// Domain controller handling chapter-window loading, gloss memoization,
/// scroll-stop DeepSeek contextual prefetching with anti-layout-shift (`Phase C1`),
/// and 1-second debounced reading progress persistence (`T2.5` & `T2.6`).
class ReaderSessionHelper {
  ReaderSessionHelper({
    required BooksDao booksDao,
    required ReaderDao readerDao,
    AiClient? aiClient,
  })  : _booksDao = booksDao,
        _readerDao = readerDao,
        _aiClient = aiClient;

  final BooksDao _booksDao;
  final ReaderDao _readerDao;
  final AiClient? _aiClient;
  static const Uuid _uuid = Uuid();

  final Map<String, List<WordGloss>> _glossCache = <String, List<WordGloss>>{};
  final Map<String, Set<String>> _chapterSeenByChapterId =
      <String, Set<String>>{};
  final Map<String, Map<String, String>> _activeContextualSenses =
      <String, Map<String, String>>{};
  final Map<String, Map<String, String>> _deferredContextualSenses =
      <String, Map<String, String>>{};
  final Set<String> _prefetchedParaIds = <String>{};

  String _cacheSignature = '';
  Timer? _progressDebounce;
  Timer? _prefetchDebounce;
  bool _disposed = false;

  Future<ReaderWindowData?> loadBookWindow({
    required String bookId,
    String? targetParagraphId,
    int? targetChapterIndex,
  }) async {
    final book = await _booksDao.getBookById(bookId);
    if (book == null) {
      return null;
    }

    final chapters = await _readerDao.getChaptersForBook(bookId);
    if (chapters.isEmpty) {
      return ReaderWindowData(
        book: book,
        chapters: const <Chapter>[],
        activeChapterIndex: 0,
        windowParagraphs: const <Paragraph>[],
        totalBookParagraphs: 0,
      );
    }

    final totalCount = await _readerDao.countParagraphsForBook(bookId);
    final desiredParaId = targetParagraphId ?? book.progressParagraphId;

    var resolvedChapterIdx = targetChapterIndex ?? 0;
    if (targetChapterIndex == null && desiredParaId != null) {
      final para = await _readerDao.getParagraphById(desiredParaId);
      if (para != null) {
        final matchIdx = chapters.indexWhere((ch) => ch.id == para.chapterId);
        if (matchIdx >= 0) {
          resolvedChapterIdx = matchIdx;
        }
      }
    }
    resolvedChapterIdx = resolvedChapterIdx.clamp(0, chapters.length - 1);

    final startCh = (resolvedChapterIdx - 1).clamp(0, chapters.length - 1);
    final endCh = (resolvedChapterIdx + 1).clamp(0, chapters.length - 1);
    final windowChapterIds = <String>[
      for (var i = startCh; i <= endCh; i++) chapters[i].id,
    ];

    final paragraphs = <Paragraph>[];
    for (final chId in windowChapterIds) {
      final chParas = await _readerDao.getParagraphsForChapter(chId);
      paragraphs.addAll(chParas);
    }

    var initialIdx = 0;
    if (targetChapterIndex != null) {
      final targetChId = chapters[resolvedChapterIdx].id;
      final found = paragraphs.indexWhere((p) => p.chapterId == targetChId);
      if (found >= 0) {
        initialIdx = found;
      }
    } else if (desiredParaId != null) {
      final found = paragraphs.indexWhere((p) => p.id == desiredParaId);
      if (found >= 0) {
        initialIdx = found;
      }
    }

    await _booksDao.touchLastOpened(bookId, DateTime.now());

    return ReaderWindowData(
      book: book,
      chapters: chapters,
      activeChapterIndex: resolvedChapterIdx,
      windowParagraphs: paragraphs,
      totalBookParagraphs: totalCount,
      initialScrollIndex: initialIdx,
    );
  }

  List<WordGloss> glossesForParagraph({
    required Paragraph paragraph,
    required int userLevel,
    required GlossDensity density,
    required bool glossEnabled,
    required Set<String> knownLemmas,
    required Set<String> vocabLemmas,
    required LexiconDataSource lexicon,
    Set<String> personalBoostLemmas = const <String>{},
  }) {
    final sig = '$userLevel:${density.name}:$glossEnabled:'
        '${Object.hashAllUnordered(knownLemmas)}:'
        '${Object.hashAllUnordered(vocabLemmas)}:'
        '${Object.hashAllUnordered(personalBoostLemmas)}';
    if (sig != _cacheSignature) {
      _glossCache.clear();
      _chapterSeenByChapterId.clear();
      _cacheSignature = sig;
    }
    final existing = _glossCache[paragraph.id];
    if (existing != null) return existing;
    final chapterSeen = _chapterSeenByChapterId.putIfAbsent(
      paragraph.chapterId, () => <String>{},
    );
    final base = selectGlosses(
      paragraph: paragraph.content,
      userLevel: userLevel,
      density: density,
      glossEnabled: glossEnabled,
      knownLemmas: knownLemmas,
      vocabLemmas: vocabLemmas,
      lexicon: lexicon,
      chapterSeenLemmas: chapterSeen,
      personalBoostLemmas: personalBoostLemmas,
    );

    final ctxOverrides = _activeContextualSenses[paragraph.id];
    final resolved = ctxOverrides == null
        ? base
        : _applyContextualOverrides(base, ctxOverrides);
    _glossCache[paragraph.id] = resolved;
    return resolved;
  }

  String? prefetchedContextSense(String paragraphId, String lemma) {
    final key = lemma.toLowerCase().trim();
    return _activeContextualSenses[paragraphId]?[key] ??
        _deferredContextualSenses[paragraphId]?[key];
  }

  /// Promotes any deferred contextual senses for paragraphs that scrolled off-screen (`C1`).
  bool flushDeferredForOffscreenParagraphs(Set<String> currentlyVisibleIds) {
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
        _glossCache.remove(paraId);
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
    _prefetchDebounce?.cancel();
    _prefetchDebounce = Timer(const Duration(milliseconds: 300), () async {
      if (_disposed || !(await ai.hasActiveEndpoint())) {
        return;
      }
      var anyAppliedVisibleOrAhead = false;
      for (final para in targetParagraphs) {
        if (_disposed || _prefetchedParaIds.contains(para.id)) {
          continue;
        }
        final cachedGlosses = _glossCache[para.id];
        if (cachedGlosses == null) {
          continue;
        }
        final targetLemmas = cachedGlosses
            .where((g) => g.kind == GlossKind.regular)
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
          );
          if (_disposed || senses.isEmpty) {
            continue;
          }
          final isVisible = visibleParagraphIds.contains(para.id);
          if (!isVisible || _isWidthCompatible(cachedGlosses, senses)) {
            _activeContextualSenses[para.id] = senses;
            _glossCache[para.id] =
                _applyContextualOverrides(cachedGlosses, senses);
            anyAppliedVisibleOrAhead = true;
          } else {
            // Defer width-changing updates on visible paragraphs to prevent layout jump.
            _deferredContextualSenses[para.id] = senses;
          }
        } catch (_) {
          // Offline / quota error: keep local dictionary glosses silently (`C1`).
        }
      }
      if (anyAppliedVisibleOrAhead && !_disposed) {
        onGlossesRefined();
      }
    });
  }

  static bool _isWidthCompatible(
    List<WordGloss> current,
    Map<String, String> senses,
  ) {
    for (final g in current) {
      if (g.kind != GlossKind.regular) continue;
      final nextZh = senses[g.lemma];
      if (nextZh != null &&
          (nextZh.runes.length - g.shortZh.runes.length).abs() > 1) {
        return false;
      }
    }
    return true;
  }

  static List<WordGloss> _applyContextualOverrides(
    List<WordGloss> base,
    Map<String, String> overrides,
  ) {
    return base.map((g) {
      if (g.kind != GlossKind.regular) return g;
      final ctx = overrides[g.lemma];
      if (ctx == null || ctx.isEmpty) return g;
      return WordGloss(
        start: g.start,
        end: g.end,
        surface: g.surface,
        lemma: g.lemma,
        shortZh: ctx,
        level: g.level,
        frq: g.frq,
        kind: g.kind,
      );
    }).toList(growable: false);
  }

  void invalidateGlossCache() {
    _glossCache.clear();
    _chapterSeenByChapterId.clear();
  }

  void scheduleProgressSave({
    required String bookId,
    required Paragraph topParagraph,
    required int totalBookParagraphs,
  }) {
    _progressDebounce?.cancel();
    _progressDebounce = Timer(const Duration(seconds: 1), () {
      persistProgressImmediately(
        bookId: bookId,
        topParagraph: topParagraph,
        totalBookParagraphs: totalBookParagraphs,
      );
    });
  }

  Future<void> persistProgressImmediately({
    required String bookId,
    required Paragraph topParagraph,
    required int totalBookParagraphs,
  }) {
    final pct = totalBookParagraphs <= 1
        ? 1.0
        : (topParagraph.index / (totalBookParagraphs - 1)).clamp(0.0, 1.0);
    return _booksDao.updateReadingProgress(
      bookId: bookId,
      paragraphId: topParagraph.id,
      progressPercent: pct,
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
    final maxIdx =
        sorted.isEmpty ? (window.initialScrollIndex + 2) : sorted.last;
    final visibleIds = <String>{
      for (final idx in sorted)
        if (idx >= 0 && idx < window.windowParagraphs.length)
          window.windowParagraphs[idx].id,
    };
    if (flushDeferredForOffscreenParagraphs(visibleIds)) {
      onGlossesRefined();
    }
    final prefetchEnd =
        (maxIdx + 2).clamp(0, window.windowParagraphs.length - 1);
    final targets = window.windowParagraphs
        .sublist(minIdx.clamp(0, prefetchEnd), prefetchEnd + 1);
    scheduleContextualPrefetch(
      targetParagraphs: targets,
      visibleParagraphIds: visibleIds,
      onGlossesRefined: onGlossesRefined,
    );
  }

  void dispose() {
    _disposed = true;
    _progressDebounce?.cancel();
    _prefetchDebounce?.cancel();
  }
}
