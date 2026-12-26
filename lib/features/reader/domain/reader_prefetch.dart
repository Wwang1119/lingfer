part of 'reader_session_controller.dart';

/// Prefetch for the active text window, with stable line breaks on screen.
extension ReaderPrefetch on ReaderSessionHelper {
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
}
