import 'dart:math' as math;

import 'pdf_page_layout.dart';

/// Input word span prior to XY-Cut ordering and character indexing (`Stage G0` / `V2.6 P0-5`).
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

  final String surface, trailingPunct, leadingPunct;
  final double x, y, w, h, clearanceAbove;
  final bool suspectMerged;
}

class _LineSegment {
  _LineSegment({required this.words})
      : minX = words.map((w) => w.x).reduce(math.min),
        maxX = words.map((w) => w.x + w.w).reduce(math.max),
        minY = words.map((w) => w.y).reduce(math.min),
        maxY = words.map((w) => w.y + w.h).reduce(math.max);

  final List<RawPdfWord> words;
  final double minX, maxX, minY, maxY;
  bool forceSpanning = false;
  bool isFurniture = false;

  double get width => maxX - minX;
  double get height => math.max(0.006, maxY - minY);

  bool isSpanningWithGutter(({double gutterX, double valleyWidth})? gutter) {
    if (forceSpanning || width >= 0.54) return true;
    if (gutter != null) {
      final half = gutter.valleyWidth * 0.5;
      return minX < gutter.gutterX - half && maxX > gutter.gutterX + half;
    }
    return minX < 0.42 && maxX > 0.58;
  }
}

final RegExp _pageNumberTokenRe =
    RegExp(r'^(\d+|[ivxlcdm]+)$', caseSensitive: false);

/// Pure-Dart Recursive XY-Cut layout analyzer (`Stage G0` & `V2.6 P0-5`).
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

    final cleanedWords = _filterOverlappingWatermarks(rawWords);
    final allSegments = _clusterIntoLineSegments(cleanedWords);
    _markPageFurniture(allSegments);

    final topFurniture = <_LineSegment>[],
        bottomFurniture = <_LineSegment>[],
        bodySegments = <_LineSegment>[];
    for (final s in allSegments) {
      if (!s.isFurniture) {
        bodySegments.add(s);
      } else {
        (s.minY < 0.5 ? topFurniture : bottomFurniture).add(s);
      }
    }

    // Pass 1 (5f): Detect primary vertical column gutter from narrow (<0.48, >=4 words) body lines,
    // tolerating <= 12% crossing lines (e.g. 3-column centered author affiliations on IEEE Page 1).
    final gutterCandidates = bodySegments
        .where((s) => s.width < 0.48 && s.words.length >= 4)
        .toList();
    final primaryGutter = _detectGutterValley(
      gutterCandidates,
      maxAllowedHits: (gutterCandidates.length * 0.12).floor(),
    );

    // Keep trailing short lines attached to an immediately preceding spanning block
    for (var i = 1; i < bodySegments.length; i++) {
      final prev = bodySegments[i - 1];
      final cur = bodySegments[i];
      if (!prev.isSpanningWithGutter(primaryGutter) ||
          cur.isSpanningWithGutter(primaryGutter)) {
        continue;
      }
      final avgH = (prev.height + cur.height) * 0.5;
      final hasSameRowPeer = bodySegments.any(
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

    final orderedColumns = <_OrderedColumnBlock>[];
    var nextColId = 0;

    for (final f in topFurniture) {
      orderedColumns.add(_OrderedColumnBlock(nextColId++, <_LineSegment>[f], true));
    }

    // Pass 2 (5f): Horizontal band split + recursive column cut on body segments
    var idx = 0;
    while (idx < bodySegments.length) {
      if (bodySegments[idx].isSpanningWithGutter(primaryGutter)) {
        final spanList = <_LineSegment>[bodySegments[idx]];
        idx += 1;
        while (idx < bodySegments.length &&
            bodySegments[idx].isSpanningWithGutter(primaryGutter)) {
          final prev = spanList.last;
          final cur = bodySegments[idx];
          if (cur.minY - prev.maxY > math.max(prev.height, cur.height) * 1.1) {
            break;
          }
          spanList.add(cur);
          idx += 1;
        }
        orderedColumns.add(_OrderedColumnBlock(nextColId++, spanList));
      } else {
        final band = <_LineSegment>[];
        while (idx < bodySegments.length &&
            !bodySegments[idx].isSpanningWithGutter(primaryGutter)) {
          band.add(bodySegments[idx]);
          idx += 1;
        }
        final splitCols = _splitColumnsRecursive(band);
        for (final colLines in splitCols) {
          colLines.sort((a, b) => a.minY.compareTo(b.minY));
          orderedColumns.add(_OrderedColumnBlock(nextColId++, colLines));
        }
      }
    }

    for (final f in bottomFurniture) {
      orderedColumns.add(_OrderedColumnBlock(nextColId++, <_LineSegment>[f], true));
    }

    // Flatten into reading-order words with lineIndex, columnIndex, punctuation & furniture flags
    final preIndexedWords = <PdfWordBox>[];
    final textBuf = StringBuffer();
    var globalLineIdx = 0;

    for (var c = 0; c < orderedColumns.length; c++) {
      final col = orderedColumns[c];
      if (c > 0 && textBuf.isNotEmpty) textBuf.write('\n\n');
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
          final curTok = '${rw.leadingPunct}${rw.surface}${rw.trailingPunct}';
          if (wIdx > 0) {
            final pRw = sortedWords[wIdx - 1];
            if (needsSpaceBetweenPdfTokens(
              '${pRw.leadingPunct}${pRw.surface}${pRw.trailingPunct}',
              curTok,
            )) {
              textBuf.write(' ');
            }
          }
          textBuf.write(curTok);
          final terminalPunct =
              RegExp(r'[.!?。！？]').hasMatch(rw.trailingPunct);

          preIndexedWords.add(PdfWordBox(
              surface: rw.surface,
              x: rw.x,
              y: rw.y,
              w: rw.w,
              h: rw.h,
              clearanceAbove: rw.clearanceAbove,
              lineIndex: globalLineIdx,
              columnIndex: col.columnIndex,
              suspectMerged: rw.suspectMerged,
              isPageFurniture: col.isFurniture,
              leadingPunct: rw.leadingPunct,
              trailingPunct: rw.trailingPunct,
              endsSentence: terminalPunct,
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

  static void _markPageFurniture(List<_LineSegment> segments) {
    if (segments.length <= 1) return;
    for (var i = 0; i < segments.length; i++) {
      final s = segments[i];
      if ((s.minY <= 0.12 || s.maxY >= 0.88) &&
          s.words.every((w) => _pageNumberTokenRe.hasMatch(w.surface.trim()))) {
        s.isFurniture = true;
        continue;
      }
      if (!(s.minY <= 0.07 || s.maxY >= 0.93) || s.words.length > 8) continue;
      var minVertGap = double.infinity;
      for (var j = 0; j < segments.length; j++) {
        if (i == j) continue;
        final other = segments[j];
        if ((other.minY <= 0.07 && s.minY <= 0.07) ||
            (other.maxY >= 0.93 && s.maxY >= 0.93)) {
          continue;
        }
        final gap =
            s.minY < other.minY ? other.minY - s.maxY : s.minY - other.maxY;
        if (gap < minVertGap) minVertGap = gap;
      }
      if (minVertGap > s.height * 2.0) s.isFurniture = true;
    }
  }

  static List<PdfWordBox> buildCharIndex(
    String pageText,
    List<PdfWordBox> orderedWords,
  ) {
    if (pageText.isEmpty || orderedWords.isEmpty) return orderedWords;
    final lowerText = pageText.toLowerCase();
    final out = <PdfWordBox>[];
    var cursor = 0;
    for (final word in orderedWords) {
      final needle = word.surface.toLowerCase();
      if (needle.isEmpty || cursor >= lowerText.length) {
        out.add(word.copyWithCharSpan(-1, -1));
        continue;
      }
      final window =
          lowerText.substring(cursor, math.min(lowerText.length, cursor + 320));
      final relIdx = window.indexOf(needle);
      if (relIdx >= 0) {
        final start = cursor + relIdx;
        cursor = start + needle.length;
        out.add(word.copyWithCharSpan(start, cursor));
      } else {
        out.add(word.copyWithCharSpan(-1, -1));
      }
    }
    return out;
  }

  /// Filters oversized background/diagonal watermark boxes that spatially overlap
  /// normal body words, while preserving non-overlapping titles and drop caps.
  static List<RawPdfWord> _filterOverlappingWatermarks(List<RawPdfWord> raw) {
    if (raw.length < 6) return raw;
    final heights = raw.map((w) => w.h).toList()..sort();
    final medianH = heights[heights.length ~/ 2];
    final normalWords =
        raw.where((w) => w.h <= medianH * 1.75).toList(growable: false);
    if (normalWords.length < 4) return raw;

    bool overlapsBody(RawPdfWord wm) {
      final ix = wm.w * 0.10;
      final iy = wm.h * 0.10;
      final wx0 = wm.x + ix;
      final wy0 = wm.y + iy;
      final wx1 = wm.x + wm.w - ix;
      final wy1 = wm.y + wm.h - iy;
      if (wx1 <= wx0 || wy1 <= wy0) return false;
      for (final o in normalWords) {
        if (identical(o, wm)) continue;
        final ox = math.min(wx1, o.x + o.w) - math.max(wx0, o.x);
        final oy = math.min(wy1, o.y + o.h) - math.max(wy0, o.y);
        if (ox > 0 &&
            oy > 0 &&
            (ox * oy) >= math.max(0.00001, o.w * o.h) * 0.28) {
          return true;
        }
      }
      return false;
    }

    final kept = <RawPdfWord>[
      for (final w in raw)
        if (!(w.h > medianH * 2.1 && overlapsBody(w))) w,
    ];
    return kept.isEmpty ? raw : kept;
  }

  static bool _hasCompatibleLineHeight(double h1, double h2) {
    final lo = math.max(0.001, math.min(h1, h2));
    final hi = math.max(h1, h2);
    return hi <= lo * 2.2;
  }

  static List<_LineSegment> _clusterIntoLineSegments(List<RawPdfWord> raw) {
    final sorted = List<RawPdfWord>.of(raw)
      ..sort((a, b) {
        final ay = a.y + a.h * 0.5;
        final by = b.y + b.h * 0.5;
        final tol = math.max(a.h, b.h) * 0.55;
        if (_hasCompatibleLineHeight(a.h, b.h) && (ay - by).abs() <= tol) {
          return a.x.compareTo(b.x);
        }
        return ay.compareTo(by);
      });

    final rows = <List<RawPdfWord>>[];
    for (final w in sorted) {
      final wy = w.y + w.h * 0.5;
      var placed = false;
      for (var i = rows.length - 1; i >= 0 && i >= rows.length - 4; i--) {
        final row = rows[i];
        final ry = row.first.y + row.first.h * 0.5;
        if (_hasCompatibleLineHeight(w.h, row.first.h) &&
            (wy - ry).abs() <= math.max(w.h, row.first.h) * 0.55) {
          row.add(w);
          placed = true;
          break;
        }
      }
      if (!placed) rows.add(<RawPdfWord>[w]);
    }

    final segments = <_LineSegment>[];
    for (final row in rows) {
      row.sort((a, b) => a.x.compareTo(b.x));
      var medianGap = 0.008;
      if (row.length >= 4) {
        final gaps = <double>[
          for (var i = 1; i < row.length; i++)
            math.max(0.0, row[i].x - (row[i - 1].x + row[i - 1].w)),
        ]..sort();
        medianGap = gaps[gaps.length ~/ 2];
      }
      var cur = <RawPdfWord>[row.first];
      for (var i = 1; i < row.length; i++) {
        final prev = cur.last;
        final next = row[i];
        final gap = next.x - (prev.x + prev.w);
        final hCap =
            math.max(0.016, math.min(0.028, math.max(prev.h, next.h) * 1.65));
        final gutterThreshold =
            math.max(0.014, math.min(hCap, medianGap * 2.35));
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
    return segments;
  }

  static ({double gutterX, double valleyWidth})? _detectGutterValley(
    List<_LineSegment> lines, {
    int maxAllowedHits = 0,
  }) {
    if (lines.length <= 1) return null;
    final globalMinX = lines.map((s) => s.minX).reduce(math.min);
    final globalMaxX = lines.map((s) => s.maxX).reduce(math.max);
    if (globalMaxX - globalMinX < 0.35) return null;

    const bins = 200;
    final startX = globalMinX + 0.08;
    final endX = globalMaxX - 0.08;
    if (endX <= startX) return null;

    int? bestRunStart, curStart;
    var bestRunLen = 0, curLen = 0;

    for (var b = 0; b < bins; b++) {
      final probeX = startX + (endX - startX) * (b / (bins - 1));
      var hits = 0;
      for (final s in lines) {
        if (s.minX < probeX && s.maxX > probeX && ++hits > maxAllowedHits) break;
      }
      if (hits <= maxAllowedHits) {
        curStart ??= b;
        if (++curLen > bestRunLen) {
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
    if (bestRunStart == null || valleyWidth < 0.015) return null;
    final gutterX =
        startX + (endX - startX) * ((bestRunStart + bestRunLen * 0.5) / bins);
    return (gutterX: gutterX, valleyWidth: valleyWidth);
  }

  static List<List<_LineSegment>> _splitColumnsRecursive(
    List<_LineSegment> band,
  ) {
    final valley = _detectGutterValley(band);
    if (valley == null) return <List<_LineSegment>>[band];
    final left =
        band.where((s) => (s.minX + s.maxX) * 0.5 < valley.gutterX).toList();
    final right =
        band.where((s) => (s.minX + s.maxX) * 0.5 >= valley.gutterX).toList();
    if (left.isEmpty || right.isEmpty) return <List<_LineSegment>>[band];
    return <List<_LineSegment>>[
      ..._splitColumnsRecursive(left),
      ..._splitColumnsRecursive(right),
    ];
  }
}

class _OrderedColumnBlock {
  const _OrderedColumnBlock(this.columnIndex, this.lines, [this.isFurniture = false]);
  final int columnIndex;
  final List<_LineSegment> lines;
  final bool isFurniture;
}
