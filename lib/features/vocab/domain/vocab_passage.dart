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

  /// Resolve offsets only for the final verified paragraph. A repeated
  /// surface in a different sentence must not steal the highlight.
  ({int start, String word})? locate(String raw) {
    final source = raw.replaceAll('’', "'").replaceAll('−', '-');
    final normalized = normalizeExtractedSentence(
      source.replaceAll('\u00ad', ''),
    );
    var start = 0;
    var end = normalized.length;
    if (text.isNotEmpty) {
      if (!canSearch) return null;
      final parts = _tokens.allMatches(normalized).toList();
      final stream = " ${parts.map((m) => m[0]!.toLowerCase()).join(' ')} ";
      final wanted = ' $_quote ';
      final index = stream.indexOf(wanted);
      if (index < 0 || stream.lastIndexOf(wanted) != index) return null;
      final before = ' '.allMatches(stream.substring(0, index)).length;
      final count = ' '.allMatches(_quote).length + 1;
      start = parts[before].start;
      end = parts[before + count - 1].end;
    }
    final sentence = normalized.substring(start, end);
    final span = locateTargetWordSpan(
      sentence: sentence,
      surface: surface,
      lemma: lemma,
    );
    if (span == null || _hasWord(sentence.substring(span.$2))) return null;
    var first = start + span.$1;
    var after = start + span.$2;
    if (source != normalized) {
      final positions = _originalSpan(source, normalized, first, after);
      if (positions == null) return null;
      (first, after) = positions;
    }
    if (after - first > 128) return null;
    return (start: first, word: raw.substring(first, after));
  }

  static final _wrapCharacter = RegExp(r'[\s\u00ad-]');
  // Normalization can remove line-break hyphens or whitespace, but
  // must preserve every other UTF-16 code unit through the target.
  static (int, int)? _originalSpan(
    String source,
    String normalized,
    int first,
    int after,
  ) {
    var cursor = 0;
    int? result;
    for (var i = 0; i < after; i++) {
      if (_wrapCharacter.hasMatch(normalized[i])) continue;
      while (cursor < source.length &&
          _wrapCharacter.hasMatch(source[cursor])) {
        cursor++;
      }
      if (cursor == source.length ||
          source.codeUnitAt(cursor) != normalized.codeUnitAt(i)) {
        return null;
      }
      if (i >= first) result ??= cursor;
      cursor++;
    }
    return result == null ? null : (result, cursor);
  }
}
