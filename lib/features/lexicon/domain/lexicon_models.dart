/// Pure Dart models and interfaces for dictionary lookup and gloss selection.
enum GlossDensity {
  low,
  medium,
  high;

  /// Window size in words per 1 allowed gloss (`docs/PLAN.md` Section 4).
  int get wordsPerGloss {
    switch (this) {
      case GlossDensity.low:
        return 40;
      case GlossDensity.medium:
        return 20;
      case GlossDensity.high:
        return 10;
    }
  }
}

enum GlossKind { regular, revisit }

class LexiconEntry {
  const LexiconEntry({
    required this.word,
    required this.phonetic,
    required this.level,
    required this.frq,
    required this.shortZh,
    required this.fullZh,
  });

  final String word;
  final String phonetic;
  final int level;
  final int frq;
  final String shortZh;
  final String fullZh;
}

class WordGloss {
  const WordGloss({
    required this.start,
    required this.end,
    required this.surface,
    required this.lemma,
    required this.shortZh,
    required this.level,
    required this.frq,
    required this.kind,
  });

  final int start;
  final int end;
  final String surface;
  final String lemma;
  final String shortZh;
  final int level;
  final int frq;
  final GlossKind kind;

  /// Higher score wins when two adjacent glosses would visually collide.
  int get priorityScore {
    if (kind == GlossKind.revisit) {
      return 100000000;
    }
    final rarity = frq <= 0 ? 70000 : frq;
    return level * 1000000 + rarity;
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is WordGloss &&
            other.start == start &&
            other.end == end &&
            other.lemma == lemma &&
            other.shortZh == shortZh &&
            other.kind == kind);
  }

  @override
  int get hashCode => Object.hash(start, end, lemma, shortZh, kind);
}

class TappedWordContext {
  const TappedWordContext({
    required this.surface,
    required this.lemma,
    required this.sentence,
    required this.paragraphId,
    this.entry,
    this.suspectMerged = false,
  });

  final String surface;
  final String lemma;
  final String sentence;
  final String paragraphId;
  final LexiconEntry? entry;
  final bool suspectMerged;
}

abstract interface class LexiconDataSource {
  LexiconEntry? lookup(String word);
  String? lemmaOf(String form);

  /// Canonical lemmas of known inflections in one reading window.
  Set<String> baseLemmasFor(Iterable<String> forms);
  Set<String> get stopwords;

  /// Samples candidate entries near [targetLevel] (`level ± 1`) for review distractors.
  List<LexiconEntry> sampleByLevel({
    required int targetLevel,
    int limit = 80,
  }) => const <LexiconEntry>[];
}
