import 'package:flutter/foundation.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/vocab_dao.dart';
import '../../lexicon/domain/adaptive_gloss_planner.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../../vocab/domain/vocab_profile_explainer.dart';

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

  bool get canPageHorizontally =>
      const {'txt', 'epub', 'catalog'}.contains(book.sourceType);
  bool get horizontal => canPageHorizontally && book.horizontalPaging == true;

  bool get isImageOnlyPdf =>
      book.sourceType == 'pdf' &&
      windowParagraphs.isNotEmpty &&
      windowParagraphs.every(
        (p) => p.sourcePdfPage != null && p.content.isEmpty,
      );

  int get firstIndex => windowParagraphs.firstOrNull?.index ?? 0;
  int get lastIndex => windowParagraphs.lastOrNull?.index ?? -1;
  Paragraph? at(int absoluteIndex) {
    final i = absoluteIndex - firstIndex;
    if (i < 0 || i >= windowParagraphs.length) return null;
    return windowParagraphs[i];
  }

  ReaderWindowData copyWithBook(Book nextBook) => ReaderWindowData(
    book: nextBook,
    chapters: chapters,
    activeChapterIndex: activeChapterIndex,
    windowParagraphs: windowParagraphs,
    totalBookParagraphs: totalBookParagraphs,
    initialScrollIndex: initialScrollIndex,
  );
}

/// Manages window-batched [AdaptiveWordSignal] loading, rule/profile cache
/// invalidation, and current-paragraph layout stability during async updates (`L3`).
///
/// Rule (`03-learning.md#L3`):
/// - Explicit setting changes (`userLevel`, `density`, `glossEnabled`,
///   `showInlineZh`, `adaptiveEnabled`, `ruleVersion`) or explicit `includeVisible`
///   commands invalidate all paragraphs immediately (`明确更改设置时更新`);
/// - Passive / async profile changes (e.g. lookup count crossing 2 study days
///   while reading the current paragraph) freeze already-rendered visible
///   paragraphs so body text NEVER jumps lines mid-read (`当前段保持稳定`), while
///   invalidating off-screen / subsequent paragraphs (`在下段更新`).
class ReaderAdaptiveGlossCache {
  final Map<String, List<WordGloss>> glossCache = <String, List<WordGloss>>{};
  final Map<String, List<WordGloss>> _frozenVisibleGlosses =
      <String, List<WordGloss>>{};
  final Map<String, Set<String>> chapterSeenByChapterId =
      <String, Set<String>>{};

  Map<String, AdaptiveWordSignal> windowSignals =
      const <String, AdaptiveWordSignal>{};
  Set<String> _windowCandidateLemmas = const <String>{};
  Set<String> _currentlyVisibleIds = const <String>{};

  String _explicitSettingsSig = '';
  String _profileDataSig = '';

  Set<String> get currentlyVisibleIds => _currentlyVisibleIds;

  void setVisibleParagraphIds(Set<String> visibleIds) {
    _currentlyVisibleIds = Set<String>.unmodifiable(visibleIds);
    releaseOffscreenFrozenParagraphs(visibleIds);
  }

  /// Locks a specific paragraph (e.g. the paragraph currently being tapped for
  /// lookup) so async lookup-day recording cannot cause it to jump lines.
  void lockParagraphStability(String paragraphId) {
    if (paragraphId.isEmpty) return;
    final current = glossCache[paragraphId];
    if (current != null) {
      _frozenVisibleGlosses[paragraphId] = current;
    }
    _currentlyVisibleIds = <String>{..._currentlyVisibleIds, paragraphId};
  }

  bool releaseOffscreenFrozenParagraphs(Set<String> visibleIds) {
    if (_frozenVisibleGlosses.isEmpty) return false;
    final offscreen = _frozenVisibleGlosses.keys
        .where((id) => !visibleIds.contains(id))
        .toList(growable: false);
    for (final id in offscreen) {
      _frozenVisibleGlosses.remove(id);
    }
    return offscreen.isNotEmpty;
  }

  Future<void> loadSignalsForParagraphWindow({
    required VocabDao? vocabDao,
    required List<Paragraph> paragraphs,
    bool forceUpdateVisible = false,
  }) async {
    _windowCandidateLemmas = extractWindowCandidateLemmasFromTexts(
      paragraphs.map((p) => p.content),
    );
    if (vocabDao == null || _windowCandidateLemmas.isEmpty) {
      windowSignals = const <String, AdaptiveWordSignal>{};
      return;
    }
    windowSignals = await vocabDao.getAdaptiveSignalsForLemmasBatch(
      _windowCandidateLemmas,
    );
    if (forceUpdateVisible) {
      clearAll();
    } else {
      invalidateOffscreenOnly();
    }
  }

  Future<void> refreshCurrentWindowSignals({
    required VocabDao? vocabDao,
    bool forceUpdateVisible = false,
  }) async {
    if (vocabDao == null || _windowCandidateLemmas.isEmpty) return;
    windowSignals = await vocabDao.getAdaptiveSignalsForLemmasBatch(
      _windowCandidateLemmas,
    );
    if (forceUpdateVisible) {
      clearAll();
    } else {
      invalidateOffscreenOnly();
    }
  }

  /// Evaluates explicit-settings vs profile-data signatures and invalidates
  /// caches accordingly, returning `true` when offscreen/prefetched entries
  /// were invalidated.
  bool reconcileSignatures({
    required int userLevel,
    required GlossDensity density,
    required bool glossEnabled,
    required bool showInlineZh,
    required bool adaptiveEnabled,
    required Set<String> knownLemmas,
    required Set<String> vocabLemmas,
    required Set<String> personalBoostLemmas,
    required Map<String, AdaptiveWordSignal> effectiveSignals,
  }) {
    final nextSettingsSig =
        '$kVocabProfileRuleVersion:$userLevel:${density.name}:'
        '$glossEnabled:$showInlineZh:$adaptiveEnabled';
    final nextProfileSig =
        '${Object.hashAllUnordered(knownLemmas)}:'
        '${Object.hashAllUnordered(vocabLemmas)}:'
        '${Object.hashAllUnordered(personalBoostLemmas)}:'
        '${Object.hashAllUnordered(effectiveSignals.values.map((s) => s.signatureHash))}';

    if (nextSettingsSig != _explicitSettingsSig) {
      _explicitSettingsSig = nextSettingsSig;
      _profileDataSig = nextProfileSig;
      clearAll();
      return true;
    }
    if (nextProfileSig != _profileDataSig) {
      _profileDataSig = nextProfileSig;
      invalidateOffscreenOnly();
      return true;
    }
    return false;
  }

  List<WordGloss>? lookupCached(String paragraphId) =>
      _frozenVisibleGlosses[paragraphId] ?? glossCache[paragraphId];

  void clearAll() {
    glossCache.clear();
    _frozenVisibleGlosses.clear();
    chapterSeenByChapterId.clear();
  }

  void invalidateOffscreenOnly() {
    for (final id in _currentlyVisibleIds) {
      final existing = _frozenVisibleGlosses[id] ?? glossCache[id];
      if (existing != null) {
        _frozenVisibleGlosses[id] = existing;
      }
    }
    glossCache.clear();
    chapterSeenByChapterId.clear();
  }
}

bool isContextualWidthCompatible(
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

List<WordGloss> applyContextualSenseOverrides(
  List<WordGloss> base,
  Map<String, String> overrides,
) {
  return base
      .map((g) {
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
      })
      .toList(growable: false);
}
