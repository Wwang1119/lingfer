import 'dart:ui';

/// Intrinsic PDF page dimensions in points (`Phase F`).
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

/// Normalized bounding box (`0.0..1.0` relative to page width & height)
/// for an individual English word on a native PDF page (`Phase F`).
class PdfWordBox {
  const PdfWordBox({
    required this.surface,
    required this.x,
    required this.y,
    required this.w,
    required this.h,
    required this.clearanceAbove,
  });

  final String surface;
  final double x;
  final double y;
  final double w;
  final double h;

  /// Normalized vertical whitespace directly above this word's line (`0.0..1.0`).
  final double clearanceAbove;

  Rect toPixelRect(Size renderedSize) {
    return Rect.fromLTWH(
      x * renderedSize.width,
      y * renderedSize.height,
      w * renderedSize.width,
      h * renderedSize.height,
    );
  }
}

/// Extracted text and word coordinate boxes for a single PDF page (`Phase F`).
class PdfPageLayoutData {
  const PdfPageLayoutData({
    required this.pageIndex,
    required this.pageText,
    required this.words,
  });

  final int pageIndex;
  final String pageText;
  final List<PdfWordBox> words;

  /// Finds the word box tapped at normalized coordinates `(nx, ny)` in `0.0..1.0`,
  /// allowing a forgiving `6px`-equivalent touch halo around small academic type.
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

  /// Extracts a clean contextual sentence from [pageText] (or nearby [words])
  /// surrounding the tapped word at [wordIndex].
  String extractSentenceForWord(int wordIndex) {
    if (wordIndex < 0 || wordIndex >= words.length) return '';
    final target = words[wordIndex].surface;
    final normalizedPage = pageText
        .replaceAll(RegExp(r'-\s*\n\s*'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    if (normalizedPage.isNotEmpty) {
      final pattern = RegExp(
        r'\b' + RegExp.escape(target) + r'\b',
        caseSensitive: false,
      );
      final match = pattern.firstMatch(normalizedPage);
      if (match != null) {
        var start = match.start;
        while (start > 0 && !'.!?'.contains(normalizedPage[start - 1])) {
          if (match.start - start > 180) break;
          start -= 1;
        }
        var end = match.end;
        while (end < normalizedPage.length &&
            !'.!?'.contains(normalizedPage[end])) {
          if (end - match.end > 180) break;
          end += 1;
        }
        if (end < normalizedPage.length) end += 1;
        final candidate = normalizedPage.substring(start, end).trim();
        if (candidate.split(' ').length >= 4) {
          return candidate;
        }
      }
    }

    final from = (wordIndex - 12).clamp(0, words.length - 1);
    final to = (wordIndex + 13).clamp(0, words.length);
    return words.sublist(from, to).map((w) => w.surface).join(' ');
  }
}
