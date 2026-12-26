import 'adaptive_gloss_planner.dart';
import 'lexicon_models.dart';
import 'word_forms.dart';

export 'adaptive_gloss_planner.dart';
export 'sentence_extractor.dart';

final RegExp _sentenceEndRegex = RegExp(r'[.!?…]["”’)\]]*\s*$');

/// Resolves the canonical lemma and [LexiconEntry] for a surface word token.
/// Returns `null` when the token is a proper noun or absent from [lexicon].
({String lemma, LexiconEntry entry})? resolveWordInLexicon({
  required String surface,
  required bool isSentenceStart,
  required LexiconDataSource lexicon,
}) {
  final strippedPossessive = stripPossessive(surface);
  if (strippedPossessive.isEmpty) {
    return null;
  }

  final lower = strippedPossessive.toLowerCase();
  final startsUpper =
      strippedPossessive.codeUnitAt(0) >= 65 &&
      strippedPossessive.codeUnitAt(0) <= 90;

  // 1. Direct lookup + ECDICT exchange table (`0:` base lemma)
  final mappedLemma = lexicon.lemmaOf(lower);
  if (mappedLemma != null) {
    final lemmaEntry = lexicon.lookup(mappedLemma);
    if (lemmaEntry != null) {
      return (lemma: mappedLemma, entry: lemmaEntry);
    }
  }

  final directEntry = lexicon.lookup(lower);
  if (directEntry != null) {
    return (lemma: lower, entry: directEntry);
  }

  // Non-sentence-initial capitalized word without lowercase entry -> proper noun
  if (!isSentenceStart && startsUpper) {
    return null;
  }

  // 2. Rule-based morphological fallback (-s/-es/-ed/-ing/-er/-est)
  for (final candidate in suffixCandidates(lower)) {
    final entry = lexicon.lookup(candidate);
    if (entry != null) {
      final base = lexicon.lemmaOf(candidate) ?? candidate;
      final baseEntry = lexicon.lookup(base) ?? entry;
      return (lemma: base, entry: baseEntry);
    }
  }

  return null;
}

/// Pure function implementing baseline + adaptive gloss selection (`T2.4` & `L3`),
/// delegating candidate precedence, personal promotion, revisit-to-short-gloss
/// upgrade, density capping, and single-occurrence deduplication to the shared
/// [planAdaptiveGlossCandidates] engine.
List<WordGloss> selectGlosses({
  required String paragraph,
  required int userLevel,
  required GlossDensity density,
  required Set<String> knownLemmas,
  required Set<String> vocabLemmas,
  required LexiconDataSource lexicon,
  bool glossEnabled = true,
  bool? adaptiveEnabled,
  bool allowLearningUpgradeToShortGloss = true,
  Set<String>? chapterSeenLemmas,
  Set<String> personalBoostLemmas = const <String>{},
  Map<String, AdaptiveWordSignal> profileSignals =
      const <String, AdaptiveWordSignal>{},
}) {
  if (paragraph.trim().isEmpty) {
    return const <WordGloss>[];
  }

  final matches = wordTokenPattern
      .allMatches(paragraph)
      .toList(growable: false);
  if (matches.isEmpty) {
    return const <WordGloss>[];
  }

  final tokens = <GlossInputToken>[
    for (var i = 0; i < matches.length; i++)
      GlossInputToken(
        tokenIndex: i,
        start: matches[i].start,
        end: matches[i].end,
        surface: paragraph.substring(matches[i].start, matches[i].end),
        isSentenceStart:
            i == 0 ||
            _isAfterSentenceBoundary(
              paragraph,
              matches[i - 1].end,
              matches[i].start,
            ),
      ),
  ];

  final planned = planAdaptiveGlossCandidates(
    tokens: tokens,
    userLevel: userLevel,
    density: density,
    knownLemmas: knownLemmas,
    vocabLemmas: vocabLemmas,
    lexicon: lexicon,
    glossEnabled: glossEnabled,
    adaptiveEnabled: adaptiveEnabled ?? personalBoostLemmas.isNotEmpty,
    allowLearningUpgradeToShortGloss: allowLearningUpgradeToShortGloss,
    chapterSeenLemmas: chapterSeenLemmas,
    personalBoostLemmas: personalBoostLemmas,
    profileSignals: profileSignals,
  );

  return planned
      .map(
        (c) => WordGloss(
          start: c.start,
          end: c.end,
          surface: c.surface,
          lemma: c.lemma,
          shortZh: c.shortZh,
          level: c.entry.level,
          frq: c.entry.frq,
          kind: c.kind,
        ),
      )
      .toList(growable: false);
}

bool _isAfterSentenceBoundary(String text, int prevEnd, int currentStart) {
  final between = text.substring(prevEnd, currentStart);
  if (between.contains('\n')) {
    return true;
  }
  return _sentenceEndRegex.hasMatch(between);
}
