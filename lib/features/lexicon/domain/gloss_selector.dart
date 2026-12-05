import 'lexicon_models.dart';

final RegExp _wordTokenRegex = RegExp(r"[A-Za-z]+(?:['’-][A-Za-z]+)*");
final RegExp _sentenceEndRegex = RegExp(r'[.!?…]["”’)\]]*\s*$');

/// Resolves the canonical lemma and [LexiconEntry] for a surface word token.
/// Returns `null` when the token is a proper noun or absent from [lexicon].
({String lemma, LexiconEntry entry})? resolveWordInLexicon({
  required String surface,
  required bool isSentenceStart,
  required LexiconDataSource lexicon,
}) {
  final normalized = surface.replaceAll('’', "'");
  // Strip possessive `'s` or `'` before lookup
  final strippedPossessive = normalized.endsWith("'s") || normalized.endsWith("'S")
      ? normalized.substring(0, normalized.length - 2)
      : (normalized.endsWith("'")
          ? normalized.substring(0, normalized.length - 1)
          : normalized);

  if (strippedPossessive.isEmpty) {
    return null;
  }

  final lower = strippedPossessive.toLowerCase();
  final startsUpper = strippedPossessive.codeUnitAt(0) >= 65 &&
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
  for (final candidate in _generateSuffixCandidates(lower)) {
    final entry = lexicon.lookup(candidate);
    if (entry != null) {
      final base = lexicon.lemmaOf(candidate) ?? candidate;
      final baseEntry = lexicon.lookup(base) ?? entry;
      return (lemma: base, entry: baseEntry);
    }
  }

  return null;
}

Iterable<String> _generateSuffixCandidates(String word) sync* {
  final len = word.length;
  if (len <= 3) {
    return;
  }

  if (word.endsWith('ies') && len > 4) {
    yield '${word.substring(0, len - 3)}y';
  }
  if (word.endsWith('es') && len > 4) {
    yield word.substring(0, len - 2);
  }
  if (word.endsWith('s') && !word.endsWith('ss')) {
    yield word.substring(0, len - 1);
  }
  if (word.endsWith('ied') && len > 4) {
    yield '${word.substring(0, len - 3)}y';
  }
  if (word.endsWith('ed') && len > 4) {
    final stem = word.substring(0, len - 2);
    yield stem;
    yield '${stem}e';
    if (stem.length >= 3 &&
        stem.codeUnitAt(stem.length - 1) == stem.codeUnitAt(stem.length - 2)) {
      yield stem.substring(0, stem.length - 1);
    }
  }
  if (word.endsWith('ing') && len > 5) {
    final stem = word.substring(0, len - 3);
    yield stem;
    yield '${stem}e';
    if (stem.length >= 3 &&
        stem.codeUnitAt(stem.length - 1) == stem.codeUnitAt(stem.length - 2)) {
      yield stem.substring(0, stem.length - 1);
    }
  }
  if (word.endsWith('ier') && len > 4) {
    yield '${word.substring(0, len - 3)}y';
  }
  if (word.endsWith('iest') && len > 5) {
    yield '${word.substring(0, len - 4)}y';
  }
  if (word.endsWith('er') && len > 4) {
    final stem = word.substring(0, len - 2);
    yield stem;
    yield '${stem}e';
  }
  if (word.endsWith('est') && len > 5) {
    final stem = word.substring(0, len - 3);
    yield stem;
    yield '${stem}e';
  }
}

/// Pure function implementing all 7 rules of `docs/PLAN.md` Section 4 (`T2.4`).
List<WordGloss> selectGlosses({
  required String paragraph,
  required int userLevel,
  required GlossDensity density,
  required Set<String> knownLemmas,
  required Set<String> vocabLemmas,
  required LexiconDataSource lexicon,
  bool glossEnabled = true,
  Set<String>? chapterSeenLemmas,
}) {
  if (paragraph.trim().isEmpty) {
    return const <WordGloss>[];
  }

  final matches = _wordTokenRegex.allMatches(paragraph).toList(growable: false);
  if (matches.isEmpty) {
    return const <WordGloss>[];
  }

  final stopwords = lexicon.stopwords;
  final revisitGlosses = <WordGloss>[];
  final regularCandidates = <WordGloss>[];
  final seenInParagraph = <String>{};

  for (var i = 0; i < matches.length; i++) {
    final match = matches[i];
    final surface = paragraph.substring(match.start, match.end);
    final isSentenceStart = i == 0 ||
        _isAfterSentenceBoundary(paragraph, matches[i - 1].end, match.start);

    final resolved = resolveWordInLexicon(
      surface: surface,
      isSentenceStart: isSentenceStart,
      lexicon: lexicon,
    );
    if (resolved == null) {
      continue;
    }

    final lemma = resolved.lemma;
    final entry = resolved.entry;

    // Known/mastered words are never annotated or revisit-underlined (`A2`)
    if (knownLemmas.contains(lemma)) {
      continue;
    }

    // Rule 7: Active learning vocab words (`vocabLemmas`) bypass density limits and emit `revisit`
    if (vocabLemmas.contains(lemma)) {
      revisitGlosses.add(
        WordGloss(
          start: match.start,
          end: match.end,
          surface: surface,
          lemma: lemma,
          shortZh: entry.shortZh,
          level: entry.level,
          frq: entry.frq,
          kind: GlossKind.revisit,
        ),
      );
      continue;
    }

    if (!glossEnabled) {
      continue;
    }

    // Rule 4: Filter by length, stopwords, knownLemmas, and userLevel
    if (surface.length < 3 ||
        entry.level <= 0 ||
        entry.level <= userLevel ||
        entry.shortZh.isEmpty ||
        knownLemmas.contains(lemma) ||
        stopwords.contains(lemma)) {
      continue;
    }

    // Rule 5: Under low & medium density, annotate a lemma only on first occurrence in chapter
    if (density != GlossDensity.high) {
      if (seenInParagraph.contains(lemma) ||
          (chapterSeenLemmas != null && chapterSeenLemmas.contains(lemma))) {
        continue;
      }
    }
    seenInParagraph.add(lemma);

    regularCandidates.add(
      WordGloss(
        start: match.start,
        end: match.end,
        surface: surface,
        lemma: lemma,
        shortZh: entry.shortZh,
        level: entry.level,
        frq: entry.frq,
        kind: GlossKind.regular,
      ),
    );
  }

  // Rule 5: Density cap + priority sort (higher level first, lower frequency / higher frq rank first)
  final totalWords = matches.length;
  final window = density.wordsPerGloss;
  final maxRegular =
      regularCandidates.isEmpty ? 0 : ((totalWords + window - 1) ~/ window);

  regularCandidates.sort((a, b) {
    final cmp = b.priorityScore.compareTo(a.priorityScore);
    return cmp != 0 ? cmp : a.start.compareTo(b.start);
  });

  final selectedRegular = regularCandidates.take(maxRegular).toList();
  if (chapterSeenLemmas != null && density != GlossDensity.high) {
    for (final g in selectedRegular) {
      chapterSeenLemmas.add(g.lemma);
    }
  }

  final combined = <WordGloss>[...revisitGlosses, ...selectedRegular]
    ..sort((a, b) => a.start.compareTo(b.start));
  return combined;
}

bool _isAfterSentenceBoundary(String text, int prevEnd, int currentStart) {
  final between = text.substring(prevEnd, currentStart);
  if (between.contains('\n')) {
    return true;
  }
  return _sentenceEndRegex.hasMatch(between);
}

const Set<String> _commonAbbreviations = <String>{
  'mr',
  'mrs',
  'ms',
  'dr',
  'prof',
  'st',
  'jr',
  'sr',
  'vs',
  'etc',
  'no',
  'fig',
  'al',
};

bool _isRealSentenceTerminator(String text, int index) {
  final ch = text[index];
  if (ch == '\n' || ch == '!' || ch == '?') {
    return true;
  }
  if (ch != '.') {
    return false;
  }
  // Decimal point (e.g. 1.87)
  if (index > 0 &&
      index + 1 < text.length &&
      text.codeUnitAt(index - 1) >= 48 &&
      text.codeUnitAt(index - 1) <= 57 &&
      text.codeUnitAt(index + 1) >= 48 &&
      text.codeUnitAt(index + 1) <= 57) {
    return false;
  }
  // Preceding token check (single uppercase initial like `O. Henry` or `Mr.`)
  var wStart = index;
  while (wStart > 0 && _wordTokenRegex.hasMatch(text[wStart - 1])) {
    wStart--;
  }
  final prevWord = text.substring(wStart, index);
  if (prevWord.length == 1 &&
      prevWord.codeUnitAt(0) >= 65 &&
      prevWord.codeUnitAt(0) <= 90) {
    return false;
  }
  if (_commonAbbreviations.contains(prevWord.toLowerCase())) {
    return false;
  }
  return true;
}

/// Extracts the enclosing sentence around [offset] within [paragraph],
/// preserving abbreviations (`Mr.`, `O. Henry`) and expanding short fragments (`A1`).
String extractSentenceAroundOffset(String paragraph, int offset) {
  final trimmedPara = paragraph.trim();
  if (trimmedPara.isEmpty) {
    return '';
  }
  final clamped = offset.clamp(0, paragraph.length - 1);
  var start = 0;
  for (var i = clamped - 1; i >= 0; i--) {
    if (_isRealSentenceTerminator(paragraph, i)) {
      start = i + 1;
      break;
    }
  }
  var end = paragraph.length;
  for (var i = clamped; i < paragraph.length; i++) {
    if (_isRealSentenceTerminator(paragraph, i)) {
      end = i + 1;
      break;
    }
  }
  final candidate = paragraph.substring(start, end).trim();
  final wordCount = _wordTokenRegex.allMatches(candidate).length;
  if (wordCount >= 3) {
    return candidate;
  }
  // If extracted fragment has < 3 words while paragraph is longer, keep paragraph context.
  final paraWords = _wordTokenRegex.allMatches(trimmedPara).length;
  if (paraWords > wordCount) {
    if (trimmedPara.length <= 220) {
      return trimmedPara;
    }
    final winStart = (clamped - 90).clamp(0, paragraph.length);
    final winEnd = (clamped + 110).clamp(0, paragraph.length);
    return paragraph.substring(winStart, winEnd).trim();
  }
  return candidate;
}
