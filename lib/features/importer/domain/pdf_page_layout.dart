import 'dart:math' as math;
import 'dart:ui';

/// Intrinsic PDF page dimensions in points (`Phase F` / `G0`).
class PdfPageDimension {
  const PdfPageDimension({
    required this.width,
    required this.height,
  });

  final double width;
  final double height;

  double get aspectRatio =>
      height <= 0 ? (1 / 1.414) : (width / height).clamp(0.35, 2.5);
}

/// Selected paragraph/range span on a native PDF page (`Stage G0` & `G2`).
class PdfParagraphSelection {
  const PdfParagraphSelection({
    required this.startWordIndex,
    required this.endWordIndex,
    required this.columnIndex,
    required this.text,
    required this.touchesPageEnd,
  });

  final int startWordIndex;
  final int endWordIndex;
  final int columnIndex;
  final String text;
  final bool touchesPageEnd;
}

/// Normalized bounding box (`0.0..1.0` relative to page width & height)
/// plus reading-order character span and line/column indices (`Stage G0`).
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
    );
  }

  Rect toPixelRect(Size renderedSize) {
    return Rect.fromLTWH(
      x * renderedSize.width,
      y * renderedSize.height,
      w * renderedSize.width,
      h * renderedSize.height,
    );
  }
}

const Set<String> _commonAbbrevs = <String>{
  'fig.',
  'sec.',
  'eq.',
  'al.',
  'e.g.',
  'i.e.',
  'vs.',
  'dr.',
  'mr.',
  'mrs.',
  'ms.',
  'no.',
  'ref.',
  'vol.',
  'pp.',
};

/// Extracted text and reading-ordered word boxes for a single PDF page (`Stage G0`).
class PdfPageLayoutData {
  const PdfPageLayoutData({
    required this.pageIndex,
    required this.pageText,
    required this.words,
  });

  final int pageIndex;
  final String pageText;
  final List<PdfWordBox> words;

  int? hitTestWordIndex(Offset localPos, Size renderedSize) {
    if (renderedSize.width <= 0 || renderedSize.height <= 0 || words.isEmpty) {
      return null;
    }
    final nx = localPos.dx / renderedSize.width;
    final ny = localPos.dy / renderedSize.height;
    final padX = 6.0 / renderedSize.width;
    final padY = 5.0 / renderedSize.height;

    int? bestIdx;
    var bestDistSq = double.infinity;

    for (var i = 0; i < words.length; i++) {
      final b = words[i];
      if (nx >= b.x - padX &&
          nx <= b.x + b.w + padX &&
          ny >= b.y - padY &&
          ny <= b.y + b.h + padY) {
        final cx = b.x + b.w * 0.5;
        final cy = b.y + b.h * 0.5;
        final d2 = (nx - cx) * (nx - cx) + (ny - cy) * (ny - cy);
        if (d2 < bestDistSq) {
          bestDistSq = d2;
          bestIdx = i;
        }
      }
    }
    return bestIdx;
  }

  /// Extracts the exact sentence containing [wordIndex] using `charStart..charEnd`
  /// in [pageText] (`Stage G0`, Section 4.3.3 — never uses first-match regex).
  String extractSentenceForWord(int wordIndex) {
    if (wordIndex < 0 || wordIndex >= words.length) return '';
    final word = words[wordIndex];

    if (word.charStart >= 0 &&
        word.charEnd <= pageText.length &&
        word.charStart < word.charEnd) {
      var start = word.charStart;
      while (start > 0) {
        if (start >= 2 && pageText.substring(start - 2, start) == '\n\n') {
          break;
        }
        final prevCh = pageText[start - 1];
        if ('.!?'.contains(prevCh) && !_endsAbbreviation(pageText, start)) {
          break;
        }
        if (word.charStart - start > 260) break;
        start -= 1;
      }

      var end = word.charEnd;
      while (end < pageText.length) {
        if (end + 1 < pageText.length &&
            pageText.substring(end, end + 2) == '\n\n') {
          break;
        }
        final ch = pageText[end];
        if ('.!?'.contains(ch) && !_endsAbbreviation(pageText, end + 1)) {
          end += 1;
          break;
        }
        if (end - word.charEnd > 260) break;
        end += 1;
      }

      final slice = pageText
          .substring(start, end)
          .replaceAll(RegExp(r'-\s*\n\s*'), '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (slice.isNotEmpty) {
        return slice;
      }
    }

    // Fallback strictly within the same column
    final colWords = <int>[];
    for (var i = 0; i < words.length; i++) {
      if (words[i].columnIndex == word.columnIndex) {
        colWords.add(i);
      }
    }
    final posInCol = colWords.indexOf(wordIndex);
    if (posInCol < 0) return word.surface;
    final from = math.max(0, posInCol - 10);
    final to = math.min(colWords.length, posInCol + 11);
    return colWords.sublist(from, to).map((idx) => words[idx].surface).join(' ');
  }

  /// Extracts the full natural paragraph around [wordIndex] strictly within
  /// its own `columnIndex`, stopping at blank lines, first-line indents, or
  /// short sentence-ending lines (`Stage G0`, Section 4.3.3).
  PdfParagraphSelection extractParagraphForWord(int wordIndex) {
    if (wordIndex < 0 || wordIndex >= words.length) {
      return const PdfParagraphSelection(
        startWordIndex: 0,
        endWordIndex: 0,
        columnIndex: 0,
        text: '',
        touchesPageEnd: false,
      );
    }
    final seed = words[wordIndex];
    final col = seed.columnIndex;

    // Group word indices in this column by lineIndex
    final lineMap = <int, List<int>>{};
    for (var i = 0; i < words.length; i++) {
      if (words[i].columnIndex == col) {
        lineMap.putIfAbsent(words[i].lineIndex, () => <int>[]).add(i);
      }
    }
    final lineKeys = lineMap.keys.toList()..sort();
    final seedLinePos = lineKeys.indexOf(seed.lineIndex);
    if (seedLinePos < 0) {
      return PdfParagraphSelection(
        startWordIndex: wordIndex,
        endWordIndex: wordIndex,
        columnIndex: col,
        text: seed.surface,
        touchesPageEnd: wordIndex == words.length - 1,
      );
    }

    final colMinX = lineKeys
        .map((k) => words[lineMap[k]!.first].x)
        .reduce(math.min);
    final colMaxX = lineKeys
        .map((k) {
          final last = words[lineMap[k]!.last];
          return last.x + last.w;
        })
        .reduce(math.max);
    final colWidth = math.max(0.05, colMaxX - colMinX);

    bool isBreakBetween(int upperLineKey, int lowerLineKey) {
      final upIdxs = lineMap[upperLineKey]!;
      final loIdxs = lineMap[lowerLineKey]!;
      final upBottom =
          upIdxs.map((i) => words[i].y + words[i].h).reduce(math.max);
      final upTop = upIdxs.map((i) => words[i].y).reduce(math.min);
      final loTop = loIdxs.map((i) => words[i].y).reduce(math.min);
      final loBottom =
          loIdxs.map((i) => words[i].y + words[i].h).reduce(math.max);
      final avgH = ((upBottom - upTop) + (loBottom - loTop)) * 0.5;

      // 1. Blank vertical gap between paragraphs
      if (loTop - upBottom > avgH * 0.85) return true;

      // 2. First-line indent on lower line
      final loLeft = words[loIdxs.first].x;
      if (loLeft - colMinX > math.max(avgH * 0.9, colWidth * 0.05)) {
        return true;
      }

      // 3. Upper line ends with terminal punctuation AND is noticeably shorter than column width
      final upRight = words[upIdxs.last].x + words[upIdxs.last].w;
      final upLastWord = words[upIdxs.last];
      var endsSentence = false;
      if (upLastWord.charEnd >= 0 && upLastWord.charEnd < pageText.length) {
        final nextCh = pageText[upLastWord.charEnd];
        endsSentence = '.!?'.contains(nextCh);
      }
      if (endsSentence && upRight < colMaxX - colWidth * 0.16) {
        return true;
      }
      return false;
    }

    var startPos = seedLinePos;
    while (startPos > 0 &&
        !isBreakBetween(lineKeys[startPos - 1], lineKeys[startPos])) {
      startPos -= 1;
    }

    var endPos = seedLinePos;
    while (endPos + 1 < lineKeys.length &&
        !isBreakBetween(lineKeys[endPos], lineKeys[endPos + 1])) {
      endPos += 1;
    }

    final startWordIdx = lineMap[lineKeys[startPos]]!.first;
    final endWordIdx = lineMap[lineKeys[endPos]]!.last;
    final text = extractTextForRange(startWordIdx, endWordIdx);
    return PdfParagraphSelection(
      startWordIndex: startWordIdx,
      endWordIndex: endWordIdx,
      columnIndex: col,
      text: text,
      touchesPageEnd: endWordIdx >= words.length - 1,
    );
  }

  String extractTextForRange(int startWordIdx, int endWordIdx) {
    if (words.isEmpty) return '';
    final s = math.min(startWordIdx, endWordIdx).clamp(0, words.length - 1);
    final e = math.max(startWordIdx, endWordIdx).clamp(0, words.length - 1);
    final first = words[s];
    final last = words[e];
    if (first.charStart >= 0 &&
        last.charEnd > first.charStart &&
        last.charEnd <= pageText.length) {
      var charEnd = last.charEnd;
      if (charEnd < pageText.length &&
          ',.;:!?)]"\''.contains(pageText[charEnd])) {
        charEnd += 1;
      }
      return pageText
          .substring(first.charStart, charEnd)
          .replaceAll(RegExp(r'-\s*\n\s*'), '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
    }
    return words.sublist(s, e + 1).map((w) => w.surface).join(' ');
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
