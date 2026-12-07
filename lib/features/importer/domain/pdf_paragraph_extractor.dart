import 'dart:math' as math;

import 'pdf_page_layout.dart';

class PdfBodyColumnGeo {
  PdfBodyColumnGeo({
    required this.colId,
    required this.lineKeys,
    required this.lineMap,
    required this.minX,
    required this.maxX,
    required this.minY,
    required this.maxY,
  });

  final int colId;
  final List<int> lineKeys;
  final Map<int, List<int>> lineMap;
  final double minX;
  final double maxX;
  final double minY;
  final double maxY;

  double get width => math.max(0.05, maxX - minX);
  bool get isNarrowBodyCol => (maxX - minX) < 0.54;
}

/// Multi-column & furniture-aware paragraph extraction (`V2.6 P0-5a, 5b, 5c`).
abstract final class PdfParagraphExtractor {
  static PdfParagraphSelection? firstBodyParagraph(PdfPageLayoutData layout) {
    if (layout.words.isEmpty) return null;
    final geos = _buildBodyColumnGeos(layout.words);
    if (geos.isEmpty) return null;
    final hasNarrow = geos.any((g) => g.isNarrowBodyCol);
    final targetCol =
        hasNarrow ? geos.firstWhere((g) => g.isNarrowBodyCol) : geos.first;
    final firstWordIdx = targetCol.lineMap[targetCol.lineKeys.first]!.first;
    return extractForWord(layout, firstWordIdx);
  }

  static PdfParagraphSelection? lastBodyParagraph(PdfPageLayoutData layout) {
    if (layout.words.isEmpty) return null;
    final lastIdx = layout.words.lastIndexWhere((w) => !w.isPageFurniture);
    if (lastIdx < 0) return null;
    return extractForWord(layout, lastIdx);
  }

  static bool shouldAutoAppendNextHead({
    required String currentParagraphText,
    required String nextHeadText,
  }) {
    final cur = currentParagraphText.trim();
    final nxt = nextHeadText.trim();
    if (cur.isEmpty || nxt.isEmpty) return false;
    final firstRune = String.fromCharCode(nxt.runes.first);
    final startsLowerOrHyphen = RegExp(r'^[a-z\-]').hasMatch(firstRune);
    if (startsLowerOrHyphen) return true;
    final curEndsSentence =
        cur.endsWith('.') || cur.endsWith('!') || cur.endsWith('?');
    return !curEndsSentence && !RegExp(r'^[A-Z]').hasMatch(firstRune);
  }

  static PdfParagraphSelection extractForWord(
    PdfPageLayoutData layout,
    int wordIndex,
  ) {
    final words = layout.words;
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
    if (seed.isPageFurniture) {
      final sameLine = <int>[
        for (var i = 0; i < words.length; i++)
          if (words[i].lineIndex == seed.lineIndex) i,
      ];
      return PdfParagraphSelection(
        startWordIndex: sameLine.first,
        endWordIndex: sameLine.last,
        columnIndex: seed.columnIndex,
        text: layout.extractTextForRange(sameLine.first, sameLine.last),
        touchesPageEnd: false,
      );
    }

    final geos = _buildBodyColumnGeos(words);
    final geoIdx = geos.indexWhere((g) => g.colId == seed.columnIndex);
    if (geoIdx < 0) {
      return PdfParagraphSelection(
        startWordIndex: wordIndex,
        endWordIndex: wordIndex,
        columnIndex: seed.columnIndex,
        text: seed.surface,
        touchesPageEnd: false,
      );
    }

    ({int startPos, int endPos}) expandInCol(PdfBodyColumnGeo g, int initPos) {
      var s = initPos;
      while (s > 0 &&
          !_isBreakBetween(layout, g, g.lineKeys[s - 1], g.lineKeys[s])) {
        s--;
      }
      var e = initPos;
      while (e + 1 < g.lineKeys.length &&
          !_isBreakBetween(layout, g, g.lineKeys[e], g.lineKeys[e + 1])) {
        e++;
      }
      return (startPos: s, endPos: e);
    }

    var startGeoIdx = geoIdx;
    final curGeo = geos[geoIdx];
    final seedPos = curGeo.lineKeys.indexOf(seed.lineIndex);
    final seedBounds = expandInCol(curGeo, math.max(0, seedPos));
    var startPos = seedBounds.startPos;
    var endGeoIdx = geoIdx;
    var endPos = seedBounds.endPos;

    while (startPos == 0 && startGeoIdx > 0) {
      final cur = geos[startGeoIdx];
      final prev = geos[startGeoIdx - 1];
      if (!_areSideBySide(prev, cur)) break;
      if (_isLineIndented(words, cur, cur.lineKeys.first) ||
          _lineEndsShortSentence(layout, prev, prev.lineKeys.last)) {
        break;
      }
      startGeoIdx -= 1;
      startPos = expandInCol(prev, prev.lineKeys.length - 1).startPos;
    }

    while (endPos == geos[endGeoIdx].lineKeys.length - 1 &&
        endGeoIdx + 1 < geos.length) {
      final cur = geos[endGeoIdx];
      final next = geos[endGeoIdx + 1];
      if (!_areSideBySide(cur, next)) break;
      if (_lineEndsShortSentence(layout, cur, cur.lineKeys.last) ||
          _isLineIndented(words, next, next.lineKeys.first)) {
        break;
      }
      endGeoIdx += 1;
      endPos = expandInCol(next, 0).endPos;
    }

    final sGeo = geos[startGeoIdx];
    final eGeo = geos[endGeoIdx];
    final startWordIdx = sGeo.lineMap[sGeo.lineKeys[startPos]]!.first;
    final endWordIdx = eGeo.lineMap[eGeo.lineKeys[endPos]]!.last;
    final lastBodyIdx = words.lastIndexWhere((w) => !w.isPageFurniture);
    final firstNarrow = geos.indexWhere((g) => g.isNarrowBodyCol);
    final firstBodyColIdx = firstNarrow >= 0 ? firstNarrow : 0;

    final reachedTop = startGeoIdx == firstBodyColIdx &&
        startPos == 0 &&
        !_isLineIndented(words, sGeo, sGeo.lineKeys.first);
    final reachedBottom = endPos == eGeo.lineKeys.length - 1 &&
        !_lineEndsShortSentence(layout, eGeo, eGeo.lineKeys.last);

    return PdfParagraphSelection(
      startWordIndex: startWordIdx,
      endWordIndex: endWordIdx,
      columnIndex: seed.columnIndex,
      text: layout.extractTextForRange(startWordIdx, endWordIdx),
      touchesPageEnd: lastBodyIdx >= 0 && endWordIdx >= lastBodyIdx,
      reachedColumnTop: reachedTop,
      reachedColumnBottom: reachedBottom,
    );
  }

  static List<PdfBodyColumnGeo> _buildBodyColumnGeos(List<PdfWordBox> words) {
    final byCol = <int, Map<int, List<int>>>{};
    final colOrder = <int>[];
    for (var i = 0; i < words.length; i++) {
      final w = words[i];
      if (w.isPageFurniture) continue;
      if (!byCol.containsKey(w.columnIndex)) {
        byCol[w.columnIndex] = <int, List<int>>{};
        colOrder.add(w.columnIndex);
      }
      byCol[w.columnIndex]!.putIfAbsent(w.lineIndex, () => <int>[]).add(i);
    }
    return colOrder.map((cid) {
      final lm = byCol[cid]!;
      final keys = lm.keys.toList()..sort();
      final minX = keys.map((k) => words[lm[k]!.first].x).reduce(math.min);
      final maxX = keys
          .map((k) => words[lm[k]!.last].x + words[lm[k]!.last].w)
          .reduce(math.max);
      final minY = keys.map((k) => words[lm[k]!.first].y).reduce(math.min);
      final maxY = keys
          .map((k) => words[lm[k]!.last].y + words[lm[k]!.last].h)
          .reduce(math.max);
      return PdfBodyColumnGeo(
        colId: cid,
        lineKeys: keys,
        lineMap: lm,
        minX: minX,
        maxX: maxX,
        minY: minY,
        maxY: maxY,
      );
    }).toList(growable: false);
  }

  static bool _areSideBySide(PdfBodyColumnGeo left, PdfBodyColumnGeo right) {
    if (!left.isNarrowBodyCol || !right.isNarrowBodyCol) return false;
    final vertOverlap =
        math.min(left.maxY, right.maxY) - math.max(left.minY, right.minY);
    return vertOverlap > 0.015 && left.minX < right.minX;
  }

  static bool _isLineIndented(
    List<PdfWordBox> words,
    PdfBodyColumnGeo g,
    int lineKey,
  ) {
    final firstW = words[g.lineMap[lineKey]!.first];
    return (firstW.x - g.minX) > math.max(firstW.h * 0.9, g.width * 0.05);
  }

  static bool _lineEndsShortSentence(
    PdfPageLayoutData layout,
    PdfBodyColumnGeo g,
    int lineKey,
  ) {
    final lastW = layout.words[g.lineMap[lineKey]!.last];
    var endsSent = lastW.endsSentence;
    if (!endsSent &&
        lastW.charEnd >= 0 &&
        lastW.charEnd < layout.pageText.length) {
      endsSent = '.!?。'.contains(layout.pageText[lastW.charEnd]);
    }
    return endsSent && (lastW.x + lastW.w) < g.maxX - g.width * 0.16;
  }

  static bool _isBreakBetween(
    PdfPageLayoutData layout,
    PdfBodyColumnGeo g,
    int upperLineKey,
    int lowerLineKey,
  ) {
    final words = layout.words;
    final upIdxs = g.lineMap[upperLineKey]!;
    final loIdxs = g.lineMap[lowerLineKey]!;
    final upBottom =
        upIdxs.map((i) => words[i].y + words[i].h).reduce(math.max);
    final upTop = upIdxs.map((i) => words[i].y).reduce(math.min);
    final loTop = loIdxs.map((i) => words[i].y).reduce(math.min);
    final loBottom =
        loIdxs.map((i) => words[i].y + words[i].h).reduce(math.max);
    final avgH = ((upBottom - upTop) + (loBottom - loTop)) * 0.5;

    if (loTop - upBottom > avgH * 0.85) return true;
    if (_isLineIndented(words, g, lowerLineKey)) return true;
    if (_lineEndsShortSentence(layout, g, upperLineKey)) return true;
    return false;
  }
}
