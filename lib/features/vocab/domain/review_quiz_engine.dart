import 'dart:math' as math;

import '../../lexicon/domain/lexicon_models.dart';

final RegExp _posPrefixRe = RegExp(
  r'^\s*(?:vt|vi|v|n|adj|adv|prep|conj|pron|num|art|int|a|ad)\.\s*',
  caseSensitive: false,
);
final RegExp _parensRe = RegExp(r'\([^)]*\)|（[^）]*）|\[[^\]]*\]|【[^】]*】');
final RegExp _hanCharRe = RegExp(r'[\u4e00-\u9fff]');
final RegExp _enWordRe = RegExp(r"[A-Za-z]+(?:['’-][A-Za-z]+)*");

class QuizChoice {
  const QuizChoice({required this.text, required this.isCorrect});

  final String text;
  final bool isCorrect;
}

typedef QuizFeedback = ({String answer, QuizChoice? picked});

/// Pick a whole gloss of at most five characters, or request self-assessment.
String normalizeChoiceSense(String raw) {
  // A long explanation is safer as a self-check than a clipped definition.
  // Prefer an entire short sense when the dictionary gives alternatives.
  String? fallback;
  for (final line
      in raw.replaceAll(_parensRe, ' ').split(RegExp(r'[\r\n;；,，、/]+'))) {
    final candidate = line.replaceFirst(_posPrefixRe, '').trim();
    if (candidate.isEmpty || candidate.runes.length > 5) continue;
    if (_hanCharRe.hasMatch(candidate)) return candidate;
    fallback ??= candidate;
  }
  return fallback ?? '';
}

/// Extracts coarse POS category (`n`, `v`, `adj`, `adv`) from dictionary entry.
String? extractCoarsePos(String fullZh) {
  final lower = fullZh.trim().toLowerCase();
  if (lower.startsWith('n.')) return 'n';
  if (lower.startsWith('v.') ||
      lower.startsWith('vt.') ||
      lower.startsWith('vi.')) {
    return 'v';
  }
  if (lower.startsWith('adj.') || lower.startsWith('a.')) return 'adj';
  if (lower.startsWith('adv.') || lower.startsWith('ad.')) return 'adv';
  return null;
}

/// Returns `true` when [a] and [b] share at least one Chinese character (`A4`).
bool sharesAnyHanCharacter(String a, String b) {
  final setA = _hanCharRe.allMatches(a).map((m) => m.group(0)!).toSet();
  if (setA.isEmpty) {
    return a == b;
  }
  for (final m in _hanCharRe.allMatches(b)) {
    if (setA.contains(m.group(0)!)) {
      return true;
    }
  }
  return false;
}

const List<(String, String)> _fallbackDistractorBank = <(String, String)>[
  ('n', '疆域'),
  ('n', '契约'),
  ('n', '脉络'),
  ('n', '枢纽'),
  ('n', '轮廓'),
  ('n', '征兆'),
  ('v', '削弱'),
  ('v', '孕育'),
  ('v', '驳斥'),
  ('v', '弥合'),
  ('v', '搁置'),
  ('v', '唤醒'),
  ('adj', '隐秘的'),
  ('adj', '冗余的'),
  ('adj', '零星的'),
  ('adj', '急剧的'),
  ('adj', '恢弘的'),
  ('adj', '脆弱的'),
  ('adv', '骤然'),
  ('adv', '勉强'),
];

/// Builds 4 character-disjoint multiple-choice options (1 correct + 3 distractors).
List<QuizChoice> buildReviewQuizChoices({
  required String lemma,
  required String contextSense,
  required String dictSense,
  required LexiconDataSource lexicon,
  int? randomSeed,
  bool allowDictionaryFallback = true,
}) {
  final lexEntry = lexicon.lookup(lemma);
  // A contextual explanation may span several clauses. A meaning-only
  // question can fall back to a complete dictionary answer instead.
  final contextual = contextSense.trim().isNotEmpty;
  final qualified = RegExp(
    r'[，,、；;\n/]',
  ).hasMatch(contextSense.replaceAll(_parensRe, ''));
  var correctText = qualified ? '' : normalizeChoiceSense(contextSense);
  if (correctText.isEmpty && (!contextual || allowDictionaryFallback)) {
    for (final raw in [
      dictSense,
      lexEntry?.shortZh ?? '',
      lexEntry?.fullZh ?? '',
    ]) {
      correctText = normalizeChoiceSense(raw);
      if (correctText.isNotEmpty) break;
    }
  }
  if (correctText.isEmpty) return const [];
  final targetLevel = lexEntry?.level ?? 4;
  final targetPos = extractCoarsePos(
    dictSense.isNotEmpty ? dictSense : (lexEntry?.fullZh ?? ''),
  );

  final sampled = List<LexiconEntry>.of(
    lexicon.sampleByLevel(
      targetLevel: targetLevel <= 0 ? 4 : targetLevel,
      limit: 120,
    ),
  );

  final rng = math.Random(randomSeed ?? lemma.hashCode);
  sampled.shuffle(rng);
  if (targetPos != null) {
    sampled.sort((a, b) {
      final aMatch = extractCoarsePos(a.fullZh) == targetPos ? 0 : 1;
      final bMatch = extractCoarsePos(b.fullZh) == targetPos ? 0 : 1;
      return aMatch.compareTo(bMatch);
    });
  }

  final chosenTexts = <String>[correctText];
  final distractors = <String>[];

  for (final cand in sampled) {
    if (distractors.length >= 3) break;
    if (cand.word.toLowerCase() == lemma.toLowerCase()) continue;
    final norm = normalizeChoiceSense(
      cand.shortZh.isNotEmpty ? cand.shortZh : cand.fullZh,
    );
    if (norm.isEmpty || norm.runes.length < 2) continue;
    if (chosenTexts.any((used) => sharesAnyHanCharacter(used, norm))) {
      continue;
    }
    chosenTexts.add(norm);
    distractors.add(norm);
  }

  // Fallback bank when lexicon is small/empty in tests
  if (distractors.length < 3) {
    final orderedBank = List<(String, String)>.of(_fallbackDistractorBank)
      ..sort((a, b) {
        final aMatch = (targetPos != null && a.$1 == targetPos) ? 0 : 1;
        final bMatch = (targetPos != null && b.$1 == targetPos) ? 0 : 1;
        return aMatch.compareTo(bMatch);
      });
    for (final item in orderedBank) {
      if (distractors.length >= 3) break;
      final norm = item.$2;
      if (chosenTexts.any((used) => sharesAnyHanCharacter(used, norm))) {
        continue;
      }
      chosenTexts.add(norm);
      distractors.add(norm);
    }
  }

  if (distractors.length != 3) return const [];
  final choices = <QuizChoice>[
    QuizChoice(text: correctText, isCorrect: true),
    for (final d in distractors) QuizChoice(text: d, isCorrect: false),
  ]..shuffle(rng);

  return choices;
}

/// Returns `true` when [sentence] contains at least 3 English words (`A1`).
bool hasUsableContextSentence(String sentence) {
  return _enWordRe.allMatches(sentence).length >= 3;
}

/// Locates `[start, end)` of [surface] or [lemma] inside [sentence] for cloze
/// blanking and highlight (`L1`), supporting hyphenated compounds
/// (`state-of-the-art`), possessives, regular y->ied/e-drop inflections, and
/// irregular forms via optional [lexicon].
(int, int)? locateTargetWordSpan({
  required String sentence,
  required String surface,
  required String lemma,
  LexiconDataSource? lexicon,
}) {
  if (sentence.isEmpty) return null;
  final cleanSurface = surface.trim();
  if (cleanSurface.isNotEmpty) {
    final normalizedSurface = cleanSurface.replaceAll('’', "'");
    final escaped = RegExp.escape(normalizedSurface).replaceAll("'", "['’]");
    final re = RegExp(
      '(?<![A-Za-z])$escaped(?![A-Za-z])',
      caseSensitive: false,
    );
    final m = re.firstMatch(sentence);
    if (m != null) return (m.start, m.end);
  }

  final cleanLemma = lemma.trim().toLowerCase();
  if (cleanLemma.isEmpty) return null;

  for (final m in _enWordRe.allMatches(sentence)) {
    final rawTok = sentence.substring(m.start, m.end).replaceAll('’', "'");
    final bare = rawTok.endsWith("'s") || rawTok.endsWith("'S")
        ? rawTok.substring(0, rawTok.length - 2)
        : rawTok;
    final lowerTok = bare.toLowerCase();
    if (_tokenMatchesLemma(lowerTok, cleanLemma, lexicon)) {
      return (m.start, m.start + bare.length);
    }
  }
  return null;
}

const Map<String, String> _commonIrregularLemmas = <String, String>{
  'went': 'go',
  'gone': 'go',
  'took': 'take',
  'taken': 'take',
  'made': 'make',
  'saw': 'see',
  'seen': 'see',
  'came': 'come',
  'knew': 'know',
  'known': 'know',
  'thought': 'think',
  'found': 'find',
  'gave': 'give',
  'given': 'give',
  'told': 'tell',
  'felt': 'feel',
  'became': 'become',
  'left': 'leave',
  'kept': 'keep',
  'held': 'hold',
  'wrote': 'write',
  'written': 'write',
  'stood': 'stand',
  'lost': 'lose',
  'paid': 'pay',
  'met': 'meet',
  'led': 'lead',
  'understood': 'understand',
  'spoke': 'speak',
  'spoken': 'speak',
  'chose': 'choose',
  'chosen': 'choose',
  'children': 'child',
  'mice': 'mouse',
  'analyses': 'analysis',
  'hypotheses': 'hypothesis',
  'phenomena': 'phenomenon',
  'criteria': 'criterion',
  'indices': 'index',
  'matrices': 'matrix',
};

bool _tokenMatchesLemma(
  String lowerTok,
  String lowerLemma,
  LexiconDataSource? lexicon,
) {
  if (lowerTok == lowerLemma) return true;
  if (_commonIrregularLemmas[lowerTok] == lowerLemma) return true;
  if (lexicon?.lemmaOf(lowerTok)?.toLowerCase() == lowerLemma) return true;
  if (lowerTok.startsWith(lowerLemma) &&
      RegExp(
        r'^(?:s|es|d|ed|ing|er|est|ly)$',
      ).hasMatch(lowerTok.substring(lowerLemma.length))) {
    return true;
  }
  // y -> ies / ied / ier / iest (e.g. study -> studied, studies)
  if (lowerLemma.endsWith('y') && lowerLemma.length >= 3) {
    final stem = lowerLemma.substring(0, lowerLemma.length - 1);
    if (lowerTok == '${stem}ies' ||
        lowerTok == '${stem}ied' ||
        lowerTok == '${stem}ier' ||
        lowerTok == '${stem}iest') {
      return true;
    }
  }
  // silent e drop -> ing / ed / er / est (e.g. observe -> observing)
  if (lowerLemma.endsWith('e') && lowerLemma.length >= 3) {
    final stem = lowerLemma.substring(0, lowerLemma.length - 1);
    if (lowerTok == '${stem}ing' ||
        lowerTok == '${stem}ed' ||
        lowerTok == '${stem}er' ||
        lowerTok == '${stem}est') {
      return true;
    }
  }
  // doubled consonant -> ed / ing (e.g. stop -> stopped)
  if (lowerLemma.length >= 3) {
    final doubled = '$lowerLemma${lowerLemma[lowerLemma.length - 1]}';
    if (lowerTok == '${doubled}ed' || lowerTok == '${doubled}ing') {
      return true;
    }
  }
  return false;
}

/// Session queue re-inserting wrong answers 3–4 items later while scoring SM-2
/// strictly on the first attempt only (`A4`).
class ReviewSessionQueue<T> {
  ReviewSessionQueue({
    required List<T> initialItems,
    required String Function(T item) idOf,
  }) : _initialCount = initialItems.length,
       _queue = List<T>.of(initialItems),
       _idOf = idOf;

  final int _initialCount;
  final List<T> _queue;
  final String Function(T item) _idOf;
  final Set<String> _firstAttemptScoredIds = <String>{};
  final Set<String> _completedIds = <String>{};
  int _skipped = 0;
  int _firstAttemptCorrectCount = 0;

  int get totalUnique => _initialCount - _skipped;
  int get pendingCount => _queue.length;
  int get completedUniqueCount => _completedIds.length;
  int get firstAttemptRememberedCount => _firstAttemptCorrectCount;
  bool get isFinished => _queue.isEmpty;
  T get current => _queue.first;

  void replaceCurrent(T updated) {
    if (_idOf(current) != _idOf(updated)) {
      throw StateError('Different review card');
    }
    _queue[0] = updated;
  }

  void discardCurrent() {
    final id = _idOf(_queue.removeAt(0));
    if (_firstAttemptScoredIds.contains(id)) {
      _completedIds.add(id);
    } else {
      _skipped++;
    }
  }

  bool get isCurrentRequeued =>
      !isFinished && _firstAttemptScoredIds.contains(_idOf(current));

  /// Inspect the score before a database write. The queue moves only on success.
  ({bool shouldWriteSm2, int sm2Grade}) previewAnswer({
    required bool isCorrect,
    bool markMastered = false,
  }) => (
    shouldWriteSm2: !isCurrentRequeued,
    sm2Grade: isCorrect ? (markMastered ? 5 : 4) : 1,
  );

  /// Records an answer for [current], removes it, and re-queues 3–4 items
  /// later if wrong. `shouldWriteSm2` is `true` ONLY on the first attempt.
  ({bool shouldWriteSm2, int sm2Grade}) submitCurrentAnswer({
    required bool isCorrect,
    bool markMastered = false,
  }) {
    final item = current;
    final id = _idOf(item);
    final result = previewAnswer(
      isCorrect: isCorrect,
      markMastered: markMastered,
    );
    _firstAttemptScoredIds.add(id);
    _queue.removeAt(0);

    if (isCorrect) {
      _completedIds.add(id);
      if (result.shouldWriteSm2) {
        _firstAttemptCorrectCount++;
      }
      return result;
    }

    // Place after up to three remaining cards. No completed questions accumulate.
    _queue.insert(math.min(3, _queue.length), item);
    return result;
  }
}
