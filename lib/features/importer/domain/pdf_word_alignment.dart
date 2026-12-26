import 'pdf_page_layout.dart';
import 'pdf_word_geometry.dart';

/// Build text and spans in a single pass over the already ordered lines.
class PdfPageTextBuilder {
  static final _terminal = RegExp(r'[.!?。！？]');
  final _text = StringBuffer();
  final _boxes = <PdfWordBox>[];
  var _lineIndex = 0;
  bool _onlyIsolatedBoxes = true;

  void addLine(
    List<RawPdfWord> words, {
    required int columnIndex,
    required bool isFurniture,
    required bool newParagraph,
  }) {
    if (words.length > 1 ||
        (_boxes.isNotEmpty && _boxes.last.columnIndex == columnIndex)) {
      _onlyIsolatedBoxes = false;
    }
    if (_text.isNotEmpty) _text.write(newParagraph ? '\n\n' : '\n');
    String? previous;
    for (final rw in words) {
      final token = '${rw.leadingPunct}${rw.surface}${rw.trailingPunct}';
      if (previous != null && needsSpaceBetweenPdfTokens(previous, token)) {
        _text.write(' ');
      }
      final start = _text.length + rw.leadingPunct.length;
      _text.write(token);
      previous = token;
      _boxes.add(
        PdfWordBox(
          surface: rw.surface,
          charStart: start,
          charEnd: start + rw.surface.length,
          x: rw.x,
          y: rw.y,
          w: rw.w,
          h: rw.h,
          clearanceAbove: rw.clearanceAbove,
          lineIndex: _lineIndex,
          columnIndex: columnIndex,
          suspectMerged: rw.suspectMerged,
          isPageFurniture: isFurniture,
          leadingPunct: rw.leadingPunct,
          trailingPunct: rw.trailingPunct,
          endsSentence: _terminal.hasMatch(rw.trailingPunct),
        ),
      );
    }
    _lineIndex++;
  }

  PdfPageLayoutData finish(int pageIndex, String? orderedPageText) {
    // Native boxes already have exact spans. Only consult legacy text for
    // a single flow or sparse, isolated boxes. Real columns can interleave.
    if (orderedPageText != null &&
        orderedPageText.trim().isNotEmpty &&
        (_boxes.isEmpty ||
            _boxes.last.columnIndex == 0 ||
            _onlyIsolatedBoxes)) {
      final aligned = alignPdfWords(orderedPageText, _boxes);
      if (aligned.every((w) => w.charStart >= 0)) {
        return PdfPageLayoutData(
          pageIndex: pageIndex,
          pageText: orderedPageText,
          words: aligned,
        );
      }
    }
    return PdfPageLayoutData(
      pageIndex: pageIndex,
      pageText: _text.toString(),
      words: _boxes,
    );
  }
}

typedef _Piece = ({String key, int start, int end});

/// Older extractors supplied a separate string whose order could differ
/// from the boxes. Retain a span only if passes from both ends agree on it.
/// All offsets refer to the original UTF-16 string, including line wraps.
List<PdfWordBox> alignPdfWords(String page, List<PdfWordBox> words) {
  if (words.isEmpty) return words;
  final pieces = _split(page);
  final positions = <String, List<int>>{};
  for (var i = 0; i < pieces.length; i++) {
    (positions[pieces[i].key] ??= []).add(i);
  }

  final needles = words.map((word) => _split(word.surface)).toList();
  List<int> match(bool forward) {
    final result = List<int>.filled(words.length, -1);
    var cursor = forward ? 0 : pieces.length;
    for (var k = 0; k < words.length; k++) {
      final index = forward ? k : words.length - 1 - k;
      final parts = needles[index];
      if (parts.isEmpty) continue;
      final candidates = positions[parts.first.key];
      if (candidates == null) continue;
      final start = forward
          ? _lowerBound(candidates, cursor)
          : _lowerBound(candidates, cursor - parts.length + 1) - 1;
      for (
        var j = start;
        j >= 0 && j < candidates.length;
        j += forward ? 1 : -1
      ) {
        final pos = candidates[j];
        if (pos + parts.length > pieces.length) continue;
        var i = 1;
        while (i < parts.length &&
            pieces[pos + i].key == parts[i].key &&
            pieces[pos + i].start - pieces[pos + i - 1].end ==
                parts[i].start - parts[i - 1].end) {
          i++;
        }
        if (i != parts.length) continue;
        result[index] = pos;
        cursor = forward ? pos + parts.length : pos;
        break;
      }
    }
    return result;
  }

  final first = match(true);
  final last = match(false);
  return [
    for (var i = 0; i < words.length; i++)
      if (first[i] >= 0 && first[i] == last[i])
        words[i].copyWithCharSpan(
          pieces[first[i]].start,
          pieces[first[i] + needles[i].length - 1].end,
        )
      else
        words[i].copyWithCharSpan(-1, -1),
  ];
}

int _lowerBound(List<int> sorted, int value) {
  var low = 0;
  var high = sorted.length;
  while (low < high) {
    final mid = (high + low) ~/ 2;
    if (sorted[mid] < value) {
      low = mid + 1;
    } else {
      high = mid;
    }
  }
  return low;
}

// Adjacent CJK characters remain individually addressable, while Latin
// words stay whole to prevent a suffix of “riverbank” matching “bank”.
const _cjk =
    r'[\p{Script=Han}\p{Script=Hiragana}\p{Script=Katakana}\p{Script=Hangul}]';
const _wordUnit =
    '(?!$_cjk)'
    r'[\p{L}\p{M}\p{N}_]';
const _wrap = r'[-\u00ad][ \t]*\r?\n[ \t]*';
final _lineBreak = RegExp(_wrap);
final _pattern = RegExp(
  '$_cjk|(?:$_wordUnit)+(?:(?:$_wrap)(?:$_wordUnit)+)*|'
  r'\S',
  unicode: true,
);
List<_Piece> _split(String raw) => [
  for (final match in _pattern.allMatches(raw))
    (
      key: match[0]!.replaceAll(_lineBreak, '').toLowerCase(),
      start: match.start,
      end: match.end,
    ),
];
