import 'dart:math' as math;
import 'dart:ui';

import 'pdf_paragraph_extractor.dart';

/// Intrinsic PDF page dimensions in points (`Phase F` / `G0`).
class PdfPageDimension {
  const PdfPageDimension({required this.width, required this.height});

  final double width;
  final double height;

  double get aspectRatio =>
      height <= 0 ? (1 / 1.414) : (width / height).clamp(0.35, 2.5);
}

/// Selected paragraph/range span on a native PDF page (`Stage G0`, `G2`, `V2.6 P0-5`).
class PdfParagraphSelection {
  const PdfParagraphSelection({
    required this.startWordIndex,
    required this.endWordIndex,
    required this.columnIndex,
    required this.text,
    required this.touchesPageEnd,
    this.reachedColumnTop = false,
    this.reachedColumnBottom = false,
  });

  final int startWordIndex;
  final int endWordIndex;
  final int columnIndex;
  final String text;
  final bool touchesPageEnd;
  final bool reachedColumnTop;
  final bool reachedColumnBottom;
}

/// Normalized bounding box (`0.0..1.0` relative to page width & height)
/// plus reading-order character span, punctuation, and furniture flags (`V2.6 P0-5`).
class PdfWordBox {
  const PdfWordBox({
    required this.surface,
    required this.x,
    required this.y,
    required this.w,
    required this.h,
    required this.clearanceAbove,
    this.lineIndex = 0,
    this.columnIndex = 0,
    this.charStart = -1,
    this.charEnd = -1,
    this.suspectMerged = false,
    this.isPageFurniture = false,
    this.leadingPunct = '',
    this.trailingPunct = '',
    this.endsSentence = false,
  });

  final String surface;
  final double x;
  final double y;
  final double w;
  final double h;
  final double clearanceAbove;
  final int lineIndex;
  final int columnIndex;
  final int charStart;
  final int charEnd;
  final bool suspectMerged;
  final bool isPageFurniture;
  final String leadingPunct;
  final String trailingPunct;
  final bool endsSentence;

  PdfWordBox copyWithCharSpan(int start, int end) {
    return PdfWordBox(
      surface: surface,
      x: x,
      y: y,
      w: w,
      h: h,
      clearanceAbove: clearanceAbove,
      lineIndex: lineIndex,
      columnIndex: columnIndex,
      charStart: start,
      charEnd: end,
      suspectMerged: suspectMerged,
      isPageFurniture: isPageFurniture,
      leadingPunct: leadingPunct,
      trailingPunct: trailingPunct,
      endsSentence: endsSentence,
    );
  }

  String get reconstructedToken => '$leadingPunct$surface$trailingPunct';

  Rect toPixelRect(Size renderedSize) {
    return Rect.fromLTWH(
      x * renderedSize.width,
      y * renderedSize.height,
      w * renderedSize.width,
      h * renderedSize.height,
    );
  }
}

final RegExp _cjkTrailRe = RegExp(
  r'[\u3000-\u30FF\u3400-\u4DBF\u4E00-\u9FFF\uFF00-\uFFEF]$',
);
final RegExp _cjkLeadRe = RegExp(
  r'^[\u3000-\u30FF\u3400-\u4DBF\u4E00-\u9FFF\uFF00-\uFFEF]',
);

/// Returns `true` when an ASCII space should be inserted between two adjacent PDF tokens.
/// Returns `false` when both sides are CJK/Kana/fullwidth characters (`深度学习` instead of `深 度 学 习`).
bool needsSpaceBetweenPdfTokens(String prev, String next) {
  if (prev.isEmpty || next.isEmpty) return false;
  return !(_cjkTrailRe.hasMatch(prev) && _cjkLeadRe.hasMatch(next));
}

String joinPdfTokens(Iterable<String> tokens) {
  final buf = StringBuffer();
  String? prev;
  for (final tok in tokens) {
    if (tok.isEmpty) continue;
    if (prev != null && needsSpaceBetweenPdfTokens(prev, tok)) {
      buf.write(' ');
    }
    buf.write(tok);
    prev = tok;
  }
  return buf.toString();
}

/// Join physical line wraps without losing number signs, ranges or CJK
/// adjacency. A hyphen inside a line is never treated as a split word.
String joinPdfLines(String raw) {
  final lines = raw
      .split(RegExp(r'\r\n?|\n'))
      .map((line) => line.trim().replaceAll(RegExp(r'\s+'), ' '));
  final result = <String>[];
  var paragraphBreak = false;
  for (final line in lines) {
    if (line.isEmpty) {
      paragraphBreak = true;
      continue;
    }
    if (result.isNotEmpty &&
        !paragraphBreak &&
        RegExp(r'[a-zA-Z]{2}-$').hasMatch(result.last) &&
        RegExp(r'^[a-z]').hasMatch(line)) {
      result.last = result.last.substring(0, result.last.length - 1);
      result.add(line);
    } else {
      if (result.isNotEmpty && needsSpaceBetweenPdfTokens(result.last, line)) {
        result.add(' ');
      }
      result.add(line);
    }
    paragraphBreak = false;
  }
  return result.join();
}

/// PdfXyCutAnalyzer already orders columns, spanning headings and lines.
/// Preserve that order when only a subset of the boxes is selected.
String textFromPdfBoxes(Iterable<PdfWordBox> words) {
  final out = StringBuffer();
  PdfWordBox? previous;
  for (final word in words) {
    if (previous != null) {
      if (word.columnIndex != previous.columnIndex) {
        out.write('\n\n');
      } else if (word.lineIndex != previous.lineIndex) {
        out.write('\n');
      } else if (needsSpaceBetweenPdfTokens(
        previous.reconstructedToken,
        word.reconstructedToken,
      )) {
        out.write(' ');
      }
    }
    out.write(word.reconstructedToken);
    previous = word;
  }
  return joinPdfLines(out.toString());
}

const Set<String> _commonAbbrevs = <String>{
  'fig.',
  'sec.',
  'eq.',
  'dr.',
  'mr.',
  'mrs.',
  'ms.',
  'vs.',
  'al.',
  'e.g.',
  'i.e.',
  'cf.',
  'no.',
  'vol.',
};

/// Extracted reading-order word coordinates and full text for a single PDF page (`Stage G0` & `V2.6 P0-5`).
class PdfPageLayoutData {
  const PdfPageLayoutData({
    required this.pageIndex,
    required this.pageText,
    required this.words,
  });

  final int pageIndex;
  final String pageText;
  final List<PdfWordBox> words;

  int? hitTestWordIndex(Offset localOffset, Size renderedSize) {
    if (words.isEmpty || renderedSize.width <= 0 || renderedSize.height <= 0) {
      return null;
    }
    final nx = localOffset.dx / renderedSize.width;
    final ny = localOffset.dy / renderedSize.height;
    int? bestIdx;
    var bestDistSq = double.infinity;
    var bestArea = double.infinity;

    for (var i = 0; i < words.length; i++) {
      final box = words[i];
      const padX = 0.008;
      const padY = 0.006;
      if (nx >= box.x - padX &&
          nx <= box.x + box.w + padX &&
          ny >= box.y - padY &&
          ny <= box.y + box.h + padY) {
        final area = math.max(0.00001, box.w * box.h);
        final dx = nx - (box.x + box.w * 0.5);
        final dy = ny - (box.y + box.h * 0.5);
        final distSq = dx * dx + dy * dy;
        if (bestIdx == null || area * 3.0 < bestArea) {
          bestIdx = i;
          bestDistSq = distSq;
          bestArea = area;
        } else if (bestArea * 3.0 < area) {
          // Prefer the tight word box over an oversized overlapping box.
          continue;
        } else if (distSq < bestDistSq) {
          bestIdx = i;
          bestDistSq = distSq;
          bestArea = area;
        }
      }
    }
    return bestIdx;
  }

  String extractSentenceForWord(int wordIndex) {
    if (wordIndex < 0 || wordIndex >= words.length) return '';
    final word = words[wordIndex];

    if (pageText.isNotEmpty &&
        word.charStart >= 0 &&
        word.charEnd > word.charStart &&
        word.charEnd <= pageText.length &&
        _hasConsistentCharOrder(wordIndex, wordIndex)) {
      var start = word.charStart;
      while (start > 0) {
        final prev = pageText[start - 1];
        if (prev == '\n' && start >= 2 && pageText[start - 2] == '\n') break;
        if ('.!?;'.contains(prev) && !_endsAbbreviation(pageText, start)) break;
        start--;
      }
      var end = word.charEnd;
      while (end < pageText.length) {
        final ch = pageText[end];
        if (ch == '\n' &&
            end + 1 < pageText.length &&
            pageText[end + 1] == '\n') {
          break;
        }
        if ('.!?;'.contains(ch) && !_endsAbbreviation(pageText, end + 1)) {
          end++;
          break;
        }
        end++;
      }
      final slice = joinPdfLines(pageText.substring(start, end));
      if (slice.isNotEmpty) return slice;
    }

    final colWords = <int>[
      for (var i = 0; i < words.length; i++)
        if (words[i].columnIndex == word.columnIndex) i,
    ];
    final posInCol = colWords.indexOf(wordIndex);
    if (posInCol < 0) return word.surface;
    final from = math.max(0, posInCol - 10);
    final to = math.min(colWords.length, posInCol + 11);
    return joinPdfTokens(
      colWords.sublist(from, to).map((idx) => words[idx].reconstructedToken),
    );
  }

  PdfParagraphSelection? extractFirstBodyParagraph() =>
      PdfParagraphExtractor.firstBodyParagraph(this);

  PdfParagraphSelection? extractLastBodyParagraph() =>
      PdfParagraphExtractor.lastBodyParagraph(this);

  PdfParagraphSelection extractParagraphForWord(int wordIndex) =>
      PdfParagraphExtractor.extractForWord(this, wordIndex);

  bool _hasConsistentCharOrder(int s, int e) {
    for (var k = s; k <= e; k++) {
      final w = words[k];
      if (w.charStart < 0 ||
          w.charEnd <= w.charStart ||
          w.charEnd > pageText.length) {
        return false;
      }
      if (k > s) {
        final prev = words[k - 1];
        if (w.charStart < prev.charEnd || (w.charStart - prev.charEnd) > 6) {
          return false;
        }
      }
    }
    return true;
  }

  String extractTextForRange(int startWordIdx, int endWordIdx) {
    if (words.isEmpty) return '';
    final s = math.min(startWordIdx, endWordIdx).clamp(0, words.length - 1);
    final e = math.max(startWordIdx, endWordIdx).clamp(0, words.length - 1);
    if (pageText.isNotEmpty && _hasConsistentCharOrder(s, e)) {
      final first = words[s];
      final last = words[e];
      var charEnd = last.charEnd;
      if (charEnd < pageText.length &&
          ',.;:!?)]"\''.contains(pageText[charEnd])) {
        charEnd += 1;
      }
      return joinPdfLines(pageText.substring(first.charStart, charEnd));
    }
    return textFromPdfBoxes(words.getRange(s, e + 1));
  }

  static bool _endsAbbreviation(String text, int periodAfterIdx) {
    final start = math.max(0, periodAfterIdx - 6);
    final snippet = text.substring(start, periodAfterIdx).toLowerCase();
    for (final abbr in _commonAbbrevs) {
      if (snippet.endsWith(abbr)) return true;
    }
    return false;
  }
}
