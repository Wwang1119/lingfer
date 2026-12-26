import '../../lexicon/domain/gloss_selector.dart';
import 'review_quiz_engine.dart';

/// One precomputed query is shared by direct validation and book search.
/// Whitespace, line-wraps and quotation marks can vary across editions.
/// Preserve word order, negation, quantities, signs and mathematical units.
class VocabPassage {
  VocabPassage({
    required String sentence,
    required this.surface,
    required this.lemma,
  }) : text = _normalize(sentence) {
    _quote = _sequence(text);
    _containsWord = _hasWord(text);
    // A literal ASCII anchor can be filtered by SQLite. Paragraphs with
    // soft hyphens or physical line breaks still need normalization in Dart.
    for (final match in _anchor.allMatches(text)) {
      final word = match[0]!;
      if (word.length > anchor.length) anchor = word;
    }
  }
  static final _anchor = RegExp('[a-z]{3,}');
  static final _tokens = RegExp(
    r'[\p{L}\p{M}]+(?:\x27[\p{L}\p{M}]+)*|\p{N}+(?:[.,]\p{N}+)*|[+=%‰±<>≤≥≠/×÷^°$€£¥-]',
    unicode: true,
  );
  static String _normalize(String raw) => normalizeExtractedSentence(
    raw.replaceAll('\u00ad', ''),
  ).replaceAll('’', "'").replaceAll('−', '-').toLowerCase();
  static String _sequence(String raw) =>
      _tokens.allMatches(raw).map((m) => m[0]!).join(' ');

  final String text;
  final String surface;
  final String lemma;
  late final String _quote;
  late final bool _containsWord;
  String anchor = '';
  bool get canSearch => _containsWord && _quote.isNotEmpty;

  bool _hasWord(String value) =>
      locateTargetWordSpan(sentence: value, surface: surface, lemma: lemma) !=
      null;

  double score(String paragraph) {
    if (paragraph.trim().isEmpty) return 0;
    final normalized = _normalize(paragraph);
    // Only the saved paragraph ID can be checked without a sentence.
    if (text.isEmpty) return _hasWord(normalized) ? .85 : 0;
    if (!canSearch) return 0;
    final haystack = ' ${_sequence(normalized)} ';
    if (!haystack.contains(' $_quote ')) return 0;
    return normalized.contains(text) ? 1 : .96;
  }
}
