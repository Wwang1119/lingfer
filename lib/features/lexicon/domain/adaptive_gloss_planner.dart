import 'gloss_selector.dart';
import 'lexicon_models.dart';
import 'personal_hint.dart';

/// Compact per-lemma personalization snapshot batch-loaded for the active
/// reading window (`L3 · 让提示随着掌握程度变化`).
class AdaptiveWordSignal {
  const AdaptiveWordSignal({
    required this.lemma,
    this.lookupDays14d = 0,
    this.recentFirstAttemptLapses = 0,
    this.lastReviewOutcome = 'none',
    this.repetitions = 0,
    this.stateSource = 'unknown',
    this.ruleVersion = 1,
    this.revision = 1,
  });

  final String lemma;
  final int lookupDays14d;
  final int recentFirstAttemptLapses;
  final String lastReviewOutcome;
  final int repetitions;
  final String stateSource;
  final int ruleVersion;
  final int revision;

  /// Qualifies for personal hint promotion (`近 14 天 >= 2 学习日主动查词` or
  /// `最近复习首次忘记`), even when within the user's selected vocabulary level.
  bool get needsExtraHelp => needsPersonalHint(
    lookupDays14d: lookupDays14d,
    recentFirstAttemptLapses: recentFirstAttemptLapses,
    lastReviewOutcome: lastReviewOutcome,
  );

  /// Answered right multiple times without recent lookup struggle (`多次答对：逐渐减少标注`).
  bool get isSteadilyRemembered =>
      !needsExtraHelp && repetitions >= 2 && lastReviewOutcome == 'remembered';

  @override
  bool operator ==(Object other) =>
      other is AdaptiveWordSignal &&
      other.lemma == lemma &&
      other.lookupDays14d == lookupDays14d &&
      other.recentFirstAttemptLapses == recentFirstAttemptLapses &&
      other.lastReviewOutcome == lastReviewOutcome &&
      other.repetitions == repetitions &&
      other.stateSource == stateSource &&
      other.ruleVersion == ruleVersion &&
      other.revision == revision;

  @override
  int get hashCode => signatureHash;

  int get signatureHash => Object.hash(
    lemma,
    lookupDays14d,
    recentFirstAttemptLapses,
    lastReviewOutcome,
    repetitions,
    stateSource,
    ruleVersion,
    revision,
  );
}

class GlossInputToken {
  const GlossInputToken({
    required this.tokenIndex,
    required this.start,
    required this.end,
    required this.surface,
    required this.isSentenceStart,
  });

  final int tokenIndex;
  final int start;
  final int end;
  final String surface;
  final bool isSentenceStart;
}

class PlannedGlossCandidate {
  const PlannedGlossCandidate({
    required this.tokenIndex,
    required this.start,
    required this.end,
    required this.surface,
    required this.lemma,
    required this.entry,
    required this.shortZh,
    required this.kind,
    required this.priorityScore,
  });

  final int tokenIndex;
  final int start;
  final int end;
  final String surface;
  final String lemma;
  final LexiconEntry entry;
  final String shortZh;
  final GlossKind kind;
  final int priorityScore;
}

/// Shared, deterministic candidate selection & priority ranking engine used by
/// both reflow paragraphs (`gloss_selector.dart`) and native PDF overlays
/// (`pdf_page_gloss_controller.dart`) (`L3`).
///
/// Precedence boundaries:
/// 1. Explicit disable / non-English language / parallel mode (`!showWordMarks`);
/// 2. Known or mastered words (`knownLemmas`) -> always suppressed;
/// 3. Personal candidates (`profileSignals` / `personalBoostLemmas`) & active
///    learning words (`vocabLemmas`):
///    - Keeps `GlossKind.regular` short glosses distinct from `GlossKind.revisit`
///      dotted underlines, never stacking both on one word;
///    - When `adaptiveEnabled && allowLearningUpgradeToShortGloss && glossEnabled`,
///      a struggling `vocabLemmas` word (`needsExtraHelp`) upgrades its underline
///      into a `regular` short gloss counted inside the density cap;
///    - Boosted personal candidates outrank lower-priority syllabus glosses while
///      preserving the original `maxRegular` density budget;
///    - Never annotates the same lemma twice within the same paragraph/page.
List<PlannedGlossCandidate> planAdaptiveGlossCandidates({
  required List<GlossInputToken> tokens,
  required int userLevel,
  required GlossDensity density,
  required Set<String> knownLemmas,
  required Set<String> vocabLemmas,
  required LexiconDataSource lexicon,
  bool isEnglishLanguage = true,
  bool showWordMarks = true,
  bool glossEnabled = true,
  bool adaptiveEnabled = false,
  bool allowLearningUpgradeToShortGloss = true,
  Set<String>? chapterSeenLemmas,
  Set<String> personalBoostLemmas = const <String>{},
  Map<String, AdaptiveWordSignal> profileSignals =
      const <String, AdaptiveWordSignal>{},
  Map<String, String>? contextualShortZh,
  int? maxRegularOverride,
}) {
  if (!isEnglishLanguage || !showWordMarks || tokens.isEmpty) {
    return const <PlannedGlossCandidate>[];
  }

  final stopwords = lexicon.stopwords;
  final revisitItems = <PlannedGlossCandidate>[];
  final regularCandidates = <PlannedGlossCandidate>[];
  final upgradedLearningFallback = <String, PlannedGlossCandidate>{};
  final seenInSegment = <String>{};

  for (final tok in tokens) {
    final resolved = resolveWordInLexicon(
      surface: tok.surface,
      isSentenceStart: tok.isSentenceStart,
      lexicon: lexicon,
    );
    if (resolved == null) continue;

    final lemma = resolved.lemma.toLowerCase();
    if (seenInSegment.contains(lemma)) continue;

    if (knownLemmas.contains(lemma)) continue;

    final entry = resolved.entry;
    final shortZh = (contextualShortZh?[lemma] ?? entry.shortZh).trim();
    final signal = adaptiveEnabled ? profileSignals[lemma] : null;
    final isPersonalStruggle =
        adaptiveEnabled &&
        ((signal?.needsExtraHelp ?? false) ||
            personalBoostLemmas.contains(lemma));

    if (vocabLemmas.contains(lemma)) {
      seenInSegment.add(lemma);
      final canUpgradeToShortGloss =
          adaptiveEnabled &&
          isPersonalStruggle &&
          glossEnabled &&
          allowLearningUpgradeToShortGloss &&
          shortZh.isNotEmpty;

      if (canUpgradeToShortGloss) {
        final prio = _computePriorityScore(
          entry: entry,
          promoted: true,
          isSavedLearningUpgrade: true,
          signal: signal,
        );
        regularCandidates.add(
          PlannedGlossCandidate(
            tokenIndex: tok.tokenIndex,
            start: tok.start,
            end: tok.end,
            surface: tok.surface,
            lemma: lemma,
            entry: entry,
            shortZh: shortZh,
            kind: GlossKind.regular,
            priorityScore: prio,
          ),
        );
        upgradedLearningFallback[lemma] = PlannedGlossCandidate(
          tokenIndex: tok.tokenIndex,
          start: tok.start,
          end: tok.end,
          surface: tok.surface,
          lemma: lemma,
          entry: entry,
          shortZh: shortZh,
          kind: GlossKind.revisit,
          priorityScore: 100000000,
        );
        continue;
      }

      // Repeatedly answered-right learning words gradually reduce chapter noise
      if (adaptiveEnabled &&
          (signal?.isSteadilyRemembered ?? false) &&
          chapterSeenLemmas != null) {
        if (chapterSeenLemmas.contains(lemma)) {
          continue;
        }
        chapterSeenLemmas.add(lemma);
      }

      revisitItems.add(
        PlannedGlossCandidate(
          tokenIndex: tok.tokenIndex,
          start: tok.start,
          end: tok.end,
          surface: tok.surface,
          lemma: lemma,
          entry: entry,
          shortZh: shortZh.isNotEmpty ? shortZh : entry.shortZh,
          kind: GlossKind.revisit,
          priorityScore: 100000000,
        ),
      );
      continue;
    }

    if (!glossEnabled) continue;

    if (tok.surface.length < 3 ||
        shortZh.isEmpty ||
        stopwords.contains(lemma) ||
        (!isPersonalStruggle &&
            (entry.level <= 0 || entry.level <= userLevel))) {
      continue;
    }

    if (density != GlossDensity.high &&
        chapterSeenLemmas != null &&
        chapterSeenLemmas.contains(lemma)) {
      continue;
    }

    seenInSegment.add(lemma);
    regularCandidates.add(
      PlannedGlossCandidate(
        tokenIndex: tok.tokenIndex,
        start: tok.start,
        end: tok.end,
        surface: tok.surface,
        lemma: lemma,
        entry: entry,
        shortZh: shortZh,
        kind: GlossKind.regular,
        priorityScore: _computePriorityScore(
          entry: entry,
          promoted: isPersonalStruggle,
          isSavedLearningUpgrade: false,
          signal: signal,
        ),
      ),
    );
  }

  final window = density.wordsPerGloss;
  final maxRegular = regularCandidates.isEmpty
      ? 0
      : (maxRegularOverride ?? ((tokens.length + window - 1) ~/ window));

  regularCandidates.sort((a, b) {
    final cmp = b.priorityScore.compareTo(a.priorityScore);
    return cmp != 0 ? cmp : a.tokenIndex.compareTo(b.tokenIndex);
  });

  final selectedRegular = regularCandidates.take(maxRegular).toList();
  final selectedRegularLemmas = <String>{
    for (final item in selectedRegular) item.lemma,
  };

  // Any upgraded learning word that didn't fit in maxRegular retains its revisit underline
  for (final entry in upgradedLearningFallback.entries) {
    if (!selectedRegularLemmas.contains(entry.key)) {
      revisitItems.add(entry.value);
    }
  }

  if (chapterSeenLemmas != null && density != GlossDensity.high) {
    for (final item in selectedRegular) {
      chapterSeenLemmas.add(item.lemma);
    }
  }

  return <PlannedGlossCandidate>[...revisitItems, ...selectedRegular]
    ..sort((a, b) => a.tokenIndex.compareTo(b.tokenIndex));
}

int _computePriorityScore({
  required LexiconEntry entry,
  required bool promoted,
  required bool isSavedLearningUpgrade,
  required AdaptiveWordSignal? signal,
}) {
  final clampedLevel = entry.level.clamp(1, 8);
  final rarity = entry.frq <= 0 ? 70000 : entry.frq;
  final base = clampedLevel * 1000000 + rarity;
  if (!promoted) return base;
  final upgradeBonus = isSavedLearningUpgrade ? 5000000 : 0;
  final lapseBonus =
      (signal?.recentFirstAttemptLapses ?? 0).clamp(0, 5) * 800000;
  final lookupBonus = (signal?.lookupDays14d ?? 0).clamp(0, 10) * 300000;
  return 20000000 + upgradeBonus + lapseBonus + lookupBonus + base;
}
