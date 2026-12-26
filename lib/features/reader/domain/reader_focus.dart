import 'dart:ui' show TextRange;

import '../../vocab/domain/review_quiz_engine.dart';

/// Temporary navigation feedback, independent of permanent highlights.
class ReaderFocus {
  const ReaderFocus(this.paragraphId, [this.range]);
  final String paragraphId;
  final TextRange? range;

  static TextRange? validatedWord(String source, String? word, int? offset) {
    if (word == null || word.trim().isEmpty || word.length > 128) return null;
    if (offset != null) {
      if (offset < 0 ||
          offset + word.length > source.length ||
          !source.startsWith(word, offset)) {
        return null;
      }
      return TextRange(start: offset, end: offset + word.length);
    }
    // Older routes carry the surface alone. Avoid guessing between two
    // occurrences when a particular sentence cannot be identified.
    final span = locateTargetWordSpan(
      sentence: source,
      surface: word,
      lemma: word,
    );
    if (span == null ||
        locateTargetWordSpan(
              sentence: source.substring(span.$2),
              surface: word,
              lemma: word,
            ) !=
            null) {
      return null;
    }
    return TextRange(start: span.$1, end: span.$2);
  }

  ReaderFocus? inSlice(String id, int start, int end) {
    if (id != paragraphId) return null;
    final target = range;
    if (target == null) return this;
    if (target.end <= start || target.start >= end) return null;
    return ReaderFocus(
      id,
      TextRange(
        start: target.start.clamp(start, end) - start,
        end: target.end.clamp(start, end) - start,
      ),
    );
  }
}
