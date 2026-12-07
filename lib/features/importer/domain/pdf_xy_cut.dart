import 'dart:math' as math;

import 'pdf_page_layout.dart';

/// Input word span prior to XY-Cut ordering and character indexing (`Stage G0`).
class RawPdfWord {
  const RawPdfWord({
    required this.surface,
    required this.x,
    required this.y,
    required this.w,
    required this.h,
    this.clearanceAbove = 0,
    this.trailingPunct = '',
    this.leadingPunct = '',
    this.suspectMerged = false,
  });

  final String surface;
  final double x;
  final double y;
  final double w;
  final double h;
  final double clearanceAbove;
  final String trailingPunct;
  final String leadingPunct;
  final bool suspectMerged;
}

class _LineSegment {
  _LineSegment({required this.words})
      : minX = words.map((w) => w.x).reduce(math.min),
        maxX = words.map((w) => w.x + w.w).reduce(math.max),
        minY = words.map((w) => w.y).reduce(math.min),
        maxY = words.map((w) => w.y + w.h).reduce(math.max);

  final List<RawPdfWord> words;
  final double minX;
  final double maxX;
  final double minY;
  final double maxY;
  bool forceSpanning = false;

  double get width => maxX - minX;
  double get height => maxY - minY;

  /// Spanning element (title, abstract, full-width caption) if wide or crossing center gutter.
  bool get isSpanning {
    if (forceSpanning || width >= 0.54) return true;
    return minX < 0.42 && maxX > 0.58;
  }
}

/// Pure-Dart Recursive XY-Cut layout analyzer (`Stage G0`, Section 4.3):
/// 1. Clusters words on the same baseline with intra-column horizontal gaps into line segments.
/// 2. Cuts horizontally into spanning bands (Title / Abstract / Full-width Figure captions)
///    vs multi-column body bands.
/// 3. Cuts multi-column bands vertically along X-axis whitespace valleys.
/// 4. Emits words in strict reading order `(band -> column -> line -> x)` with
///    `columnIndex`, `lineIndex`, and monotonic `charStart` / `charEnd`.
abstract final class PdfXyCutAnalyzer {
  static PdfPageLayoutData analyze({
    required int pageIndex,
    required List<RawPdfWord> rawWords,
    String? orderedPageText,
  }) {
    if (rawWords.isEmpty) {
      return PdfPageLayoutData(
        pageIndex: pageIndex,
        pageText: orderedPageText ?? '',
        words: const <PdfWordBox>[],
      );
    }

    final segments = _clusterIntoLineSegments(rawWords);
    final orderedColumns = <_OrderedColumnBlock>[];
    var nextColId = 0;

    // Step 1: Horizontal band split separating spanning elements from column bands
    var idx = 0;
    while (idx < segments.length) {
      if (segments[idx].isSpanning) {
        final spanList = <_LineSegment>[segments[idx]];
        idx += 1;
        while (idx < segments.length && segments[idx].isSpanning) {
          // Separate distinct spanning blocks (e.g. Title vs Abstract) if gap is large
          final prev = spanList.last;
          final cur = segments[idx];
          if (cur.minY - prev.maxY > math.max(prev.height, cur.height) * 1.1) {
            break;
          }
          spanList.add(cur);
          idx += 1;
        }
        orderedColumns.add(
          _OrderedColumnBlock(columnIndex: nextColId++, lines: spanList),
        );
      } else {
        final band = <_LineSegment>[];
        while (idx < segments.length && !segments[idx].isSpanning) {
          band.add(segments[idx]);
          idx += 1;
        }
        final splitCols = _splitColumnsRecursive(band);
        for (final colLines in splitCols) {
          colLines.sort((a, b) => a.minY.compareTo(b.minY));
          orderedColumns.add(
            _OrderedColumnBlock(columnIndex: nextColId++, lines: colLines),
          );
        }
      }
    }

    // Step 2: Flatten into reading-order words with lineIndex & columnIndex
    final preIndexedWords = <PdfWordBox>[];
    final textBuf = StringBuffer();
    var globalLineIdx = 0;

    for (var c = 0; c < orderedColumns.length; c++) {
      final col = orderedColumns[c];
      if (c > 0 && textBuf.isNotEmpty) {
        textBuf.write('\n\n');
      }
      for (var l = 0; l < col.lines.length; l++) {
        final seg = col.lines[l];
        if (l > 0) {
          final prevSeg = col.lines[l - 1];
          final gap = seg.minY - prevSeg.maxY;
          final avgH = (seg.height + prevSeg.height) * 0.5;
          textBuf.write(gap > avgH * 0.85 ? '\n\n' : '\n');
        }
        final sortedWords = List<RawPdfWord>.of(seg.words)
          ..sort((a, b) => a.x.compareTo(b.x));
        for (var wIdx = 0; wIdx < sortedWords.length; wIdx++) {
          final rw = sortedWords[wIdx];
          if (wIdx > 0) textBuf.write(' ');
          if (rw.leadingPunct.isNotEmpty) textBuf.write(rw.leadingPunct);
          textBuf.write(rw.surface);
          if (rw.trailingPunct.isNotEmpty) textBuf.write(rw.trailingPunct);

          preIndexedWords.add(
            PdfWordBox(
              surface: rw.surface,
              x: rw.x,
              y: rw.y,
              w: rw.w,
              h: rw.h,
              clearanceAbove: rw.clearanceAbove,
              lineIndex: globalLineIdx,
              columnIndex: col.columnIndex,
              suspectMerged: rw.suspectMerged,
            ),
          );
        }
        globalLineIdx += 1;
      }
    }

    final resolvedText =
        (orderedPageText != null && orderedPageText.trim().isNotEmpty)
            ? orderedPageText
            : textBuf.toString();

    final indexedWords = buildCharIndex(resolvedText, preIndexedWords);
    return PdfPageLayoutData(
      pageIndex: pageIndex,
      pageText: resolvedText,
      words: indexedWords,
    );
  }

  /// Monotonic single-pass pointer scan mapping each ordered [PdfWordBox]
  /// to `[charStart, charEnd)` in [pageText] (`Stage G0`, Section 4.3.3).
  static List<PdfWordBox> buildCharIndex(
    String pageText,
    List<PdfWordBox> orderedWords,
  ) {
    if (pageText.isEmpty || orderedWords.isEmpty) {
      return orderedWords;
    }
    final lowerText = pageText.toLowerCase();
    final out = <PdfWordBox>[];
    var cursor = 0;

    for (final word in orderedWords) {
      final needle = word.surface.toLowerCase();
      if (needle.isEmpty || cursor >= lowerText.length) {
        out.add(word.copyWithCharSpan(-1, -1));
        continue;
      }
      final searchLimit = math.min(lowerText.length, cursor + 320);
      final window = lowerText.substring(cursor, searchLimit);
      final relIdx = window.indexOf(needle);
      if (relIdx >= 0) {
        final start = cursor + relIdx;
        final end = start + needle.length;
        out.add(word.copyWithCharSpan(start, end));
        cursor = end;
      } else {
        // Degrade gracefully to empty interval without poisoning monotonic cursor
        out.add(word.copyWithCharSpan(-1, -1));
      }
    }
    return out;
  }

  static List<_LineSegment> _clusterIntoLineSegments(List<RawPdfWord> raw) {
    final sorted = List<RawPdfWord>.of(raw)..sort((a, b) {
        final ay = a.y + a.h * 0.5;
        final by = b.y + b.h * 0.5;
        final tol = math.max(a.h, b.h) * 0.55;
        if ((ay - by).abs() <= tol) {
          return a.x.compareTo(b.x);
        }
        return ay.compareTo(by);
      });

    // Group into vertical rows first, then split rows across wide horizontal column gutters
    final rows = <List<RawPdfWord>>[];
    for (final w in sorted) {
      final wy = w.y + w.h * 0.5;
      var placed = false;
      for (var i = rows.length - 1; i >= 0 && i >= rows.length - 4; i--) {
        final row = rows[i];
        final ry = row.first.y + row.first.h * 0.5;
        final maxH = math.max(w.h, row.first.h);
        if ((wy - ry).abs() <= maxH * 0.55) {
          row.add(w);
          placed = true;
          break;
        }
      }
      if (!placed) {
        rows.add(<RawPdfWord>[w]);
      }
    }

    final segments = <_LineSegment>[];
    for (final row in rows) {
      row.sort((a, b) => a.x.compareTo(b.x));
      var cur = <RawPdfWord>[row.first];
      for (var i = 1; i < row.length; i++) {
        final prev = cur.last;
        final next = row[i];
        final gap = next.x - (prev.x + prev.w);
        final gutterThreshold = math.max(0.032, math.max(prev.h, next.h) * 2.1);
        if (gap > gutterThreshold) {
          segments.add(_LineSegment(words: cur));
          cur = <RawPdfWord>[next];
        } else {
          cur.add(next);
        }
      }
      segments.add(_LineSegment(words: cur));
    }

    segments.sort((a, b) => a.minY.compareTo(b.minY));
    // Keep trailing short lines attached to an immediately preceding spanning block
    for (var i = 1; i < segments.length; i++) {
      final prev = segments[i - 1];
      final cur = segments[i];
      if (!prev.isSpanning || cur.isSpanning) continue;
      final avgH = (prev.height + cur.height) * 0.5;
      final hasSameRowPeer = segments.any(
        (other) =>
            !identical(other, cur) &&
            ((other.minY + other.maxY) * 0.5 - (cur.minY + cur.maxY) * 0.5)
                    .abs() <=
                avgH * 0.6,
      );
      if (!hasSameRowPeer && (cur.minY - prev.maxY) <= avgH * 0.8) {
        cur.forceSpanning = true;
      }
    }
    return segments;
  }

  static List<List<_LineSegment>> _splitColumnsRecursive(
    List<_LineSegment> band,
  ) {
    if (band.length <= 1) return <List<_LineSegment>>[band];

    final globalMinX = band.map((s) => s.minX).reduce(math.min);
    final globalMaxX = band.map((s) => s.maxX).reduce(math.max);
    if (globalMaxX - globalMinX < 0.35) {
      return <List<_LineSegment>>[band];
    }

    // Sweep 200 vertical probes across [globalMinX + 0.08 .. globalMaxX - 0.08]
    const bins = 200;
    final startX = globalMinX + 0.08;
    final endX = globalMaxX - 0.08;
    if (endX <= startX) return <List<_LineSegment>>[band];

    int? bestRunStart;
    var bestRunLen = 0;
    int? curStart;
    var curLen = 0;

    for (var b = 0; b < bins; b++) {
      final probeX = startX + (endX - startX) * (b / (bins - 1));
      final hit = band.any((s) => s.minX < probeX && s.maxX > probeX);
      if (!hit) {
        curStart ??= b;
        curLen += 1;
        if (curLen > bestRunLen) {
          bestRunLen = curLen;
          bestRunStart = curStart;
        }
      } else {
        curStart = null;
        curLen = 0;
      }
    }

    final valleyWidth =
        bestRunLen == 0 ? 0.0 : (endX - startX) * (bestRunLen / bins);
    if (bestRunStart == null || valleyWidth < 0.015) {
      return <List<_LineSegment>>[band];
    }

    final splitX =
        startX + (endX - startX) * ((bestRunStart + bestRunLen * 0.5) / bins);
    final left = band.where((s) => (s.minX + s.maxX) * 0.5 < splitX).toList();
    final right = band.where((s) => (s.minX + s.maxX) * 0.5 >= splitX).toList();
    if (left.isEmpty || right.isEmpty) {
      return <List<_LineSegment>>[band];
    }

    return <List<_LineSegment>>[
      ..._splitColumnsRecursive(left),
      ..._splitColumnsRecursive(right),
    ];
  }
}

class _OrderedColumnBlock {
  const _OrderedColumnBlock({
    required this.columnIndex,
    required this.lines,
  });

  final int columnIndex;
  final List<_LineSegment> lines;
}
