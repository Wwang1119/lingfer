import 'package:characters/characters.dart';

import '../errors/app_error.dart';

/// Limits use UTF-16 code units, just like the JavaScript proxy. Cutting by
/// code units alone can split a combining mark, flag or emoji sequence.
abstract final class AiText {
  static const int sentence = 1200;
  static const int paragraph = 2400;
  static const int translation = 2000;
  static const int ocr = 6000;
  static const int passage = 3600;
  static const int overview = 2600;
  static const int chapter = 400;
  static const int extra = 1000;

  /// Keep all text, preferring a complete sentence, then a word boundary.
  /// Whitespace is retained in the source slices so callers can reconstruct
  /// the input exactly, including hard line breaks in OCR output.
  static List<String> split(String source, int limit) {
    if (source.length <= limit) return [source];
    final parts = <String>[];
    var start = 0, cursor = 0, stop = 0, space = 0;
    for (final glyph in source.characters) {
      if (glyph.length > limit) {
        throw const LingferError(
          kind: LingferErrorKind.inputTooLong,
          userMessage: '选段含有过长的组合字符，请缩小选择范围后重试。',
        );
      }
      if (cursor + glyph.length > start + limit) {
        final min = start + limit ~/ 2;
        final cut = stop > min
            ? stop
            : space > min
            ? space
            : cursor;
        parts.add(source.substring(start, cut));
        start = cut;
        // A single very large grapheme may not fit in the remaining space.
        if (cursor + glyph.length > start + limit) {
          parts.add(source.substring(start, cursor));
          start = cursor;
        }
      }
      cursor += glyph.length;
      if (glyph.trim().isEmpty) {
        space = cursor;
        if (glyph.contains('\n') || stop == cursor - glyph.length) {
          stop = cursor;
        }
      } else if ('.!?。！？；;'.contains(glyph)) {
        stop = cursor;
      }
    }
    if (start < source.length) parts.add(source.substring(start));
    return parts;
  }

  /// Metadata may be shortened. The user's actual selection is always
  /// chunked, or rejected explicitly if the task requires one coherent span.
  static String prefix(String text, int limit) {
    if (text.length <= limit) return text;
    var end = 0;
    for (final glyph in text.characters) {
      if (end + glyph.length > limit) break;
      end += glyph.length;
    }
    return text.substring(0, end);
  }

  static String focus(String text, String word, int limit) {
    if (text.length <= limit) return text;
    final match = RegExp(
      RegExp.escape(word),
      caseSensitive: false,
    ).firstMatch(text);
    if (match == null) return prefix(text, limit);
    final start = (match.start - limit ~/ 2).clamp(0, text.length - limit);
    var cursor = 0;
    for (final glyph in text.characters) {
      if (cursor >= start) break;
      cursor += glyph.length;
    }
    return prefix(text.substring(cursor), limit).trim();
  }
}
