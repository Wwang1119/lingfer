import 'dart:math' as math;
import 'dart:ui' show Rect;

import '../../lexicon/domain/lexicon_models.dart';

final RegExp _fullAscenderRe = RegExp(r'''[bdfhkl\[\]{}()'"“”‘’!?0-9]''');
final RegExp _dottedAscenderRe = RegExp(r'[ij]');
final RegExp _capOrTStemRe = RegExp(r'[A-Zt]');
final RegExp _clauseSplitRe = RegExp(r'[；;，,、/]');
final RegExp _parensRe = RegExp(r'（[^）]*）|\([^)]*\)');
final RegExp _trailingParticlesRe = RegExp(r'[的地得着了]+$');

/// Estimates the visible top of Latin glyph ink above the alphabetic baseline
/// as a fraction of scaled `fontSize` (calibrated against `Literata-Regular.ttf`).
double estimateLatinGlyphTopRatio(String surface) {
  if (surface.isEmpty) return 0.78;
  if (_fullAscenderRe.hasMatch(surface)) return 0.86;
  if (_dottedAscenderRe.hasMatch(surface)) return 0.80;
  if (_capOrTStemRe.hasMatch(surface)) return 0.75;
  return 0.60;
}

/// Estimates visible descender depth below the alphabetic baseline as a fraction of `fontSize`.
double estimateLatinGlyphBottomRatio(String surface) {
  return RegExp(r'[gpqy,;()]').hasMatch(surface) ? 0.26 : 0.04;
}

/// Produces a shorter Chinese gloss for tight horizontal spaces, or `null`
/// when [shortZh] cannot be meaningfully shortened (`R2`).
String? shortenGlossForTightSpace(String shortZh) {
  final raw = shortZh.trim();
  if (raw.isEmpty) return null;
  final rawLen = raw.runes.length;
  if (rawLen <= 2) return null;

  var candidate = raw.replaceAll(_parensRe, '').trim();
  final clauses = candidate
      .split(_clauseSplitRe)
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty);
  if (clauses.isNotEmpty) {
    candidate = clauses.first;
  }
  if (candidate.runes.length >= 3) {
    final stripped = candidate.replaceFirst(_trailingParticlesRe, '').trim();
    if (stripped.runes.length >= 2) {
      candidate = stripped;
    }
  }
  if (candidate.runes.length >= rawLen && rawLen >= 4) {
    final runes = candidate.runes.toList(growable: false);
    candidate = '${String.fromCharCodes(runes.take(2))}…';
  } else if (candidate.runes.length > 4) {
    final runes = candidate.runes.toList(growable: false);
    candidate = '${String.fromCharCodes(runes.take(3))}…';
  }

  if (candidate.isEmpty || candidate.runes.length >= rawLen) {
    return null;
  }
  return candidate;
}

class RawGlossCandidateBox {
  const RawGlossCandidateBox({
    required this.gloss,
    required this.wordLeft,
    required this.wordRight,
    required this.lineTop,
    required this.lineBottom,
    required this.glossWidth,
    this.lineIndex,
    this.englishInkTop,
    this.englishInkBottom,
    this.glossTop,
    this.glossBottom,
    this.minAllowedTop,
    this.compactText,
    this.compactGlossWidth,
  });

  final WordGloss gloss;
  final double wordLeft;
  final double wordRight;
  double get wordCenter => (wordLeft + wordRight) * 0.5;
  double get wordWidth => math.max(0.0, wordRight - wordLeft);
  final double lineTop;
  final double lineBottom;
  final double glossWidth;
  final int? lineIndex;
  final double? englishInkTop;
  final double? englishInkBottom;
  final double? glossTop;
  final double? glossBottom;
  final double? minAllowedTop;
  final String? compactText;
  final double? compactGlossWidth;
}

class PlacedGlossBox {
  const PlacedGlossBox({
    required this.gloss,
    required this.glossLeft,
    required this.glossRight,
    required this.wordLeft,
    required this.wordRight,
    required this.lineTop,
    required this.lineBottom,
    this.displayText,
    this.lineIndex = 0,
    this.glossTop = 0,
    this.glossBottom = 0,
    this.englishInkTop = 0,
    this.englishInkBottom = 0,
  });

  final WordGloss gloss;
  final String? displayText;
  final int lineIndex;
  final double glossLeft;
  final double glossRight;
  final double glossTop;
  final double glossBottom;
  final double wordLeft;
  final double wordRight;
  final double lineTop;
  final double lineBottom;
  final double englishInkTop;
  final double englishInkBottom;

  String get effectiveText => displayText ?? gloss.shortZh;
  Rect get glossRect =>
      Rect.fromLTRB(glossLeft, glossTop, glossRight, glossBottom);
  Rect get englishInkRect =>
      Rect.fromLTRB(wordLeft, englishInkTop, wordRight, englishInkBottom);
  Rect get wordSelectionRect =>
      Rect.fromLTRB(wordLeft, lineTop, wordRight, lineBottom);
}

/// Resolves non-overlapping gloss placements clamped inside `[0, maxWidth]`
/// strictly following `docs/PLAN.md` Section 5 & `R2`:
/// 1. Priority: horizontal center over target word;
/// 2. Handles line edges, adjacent difficult words (bounded nudge keeping word pairing),
///    narrow screens, and long Chinese labels (falling back to [RawGlossCandidateBox.compactText]);
/// 3. Never overlaps previous-line descenders, revisit underlines, or tap hit-boxes.
List<PlacedGlossBox> resolveNonOverlappingGlosses({
  required List<RawGlossCandidateBox> candidates,
  required double maxWidth,
  double minHorizontalGap = 4.0,
  double sameLineTolerance = 10.0,
}) {
  if (candidates.isEmpty || maxWidth <= 0) {
    return const <PlacedGlossBox>[];
  }

  final sorted = List<RawGlossCandidateBox>.of(candidates)
    ..sort((a, b) {
      final prio = b.gloss.priorityScore.compareTo(a.gloss.priorityScore);
      return prio != 0 ? prio : a.gloss.start.compareTo(b.gloss.start);
    });

  final acceptedRegular = <PlacedGlossBox>[];
  final revisitBoxes = <PlacedGlossBox>[];

  for (final cand in sorted) {
    final eInkTop = cand.englishInkTop ?? cand.lineTop;
    final eInkBottom = cand.englishInkBottom ?? cand.lineBottom;

    if (cand.gloss.kind == GlossKind.revisit) {
      revisitBoxes.add(
        PlacedGlossBox(
          gloss: cand.gloss,
          displayText: '',
          lineIndex: cand.lineIndex ?? 0,
          glossLeft: cand.wordLeft.clamp(0.0, maxWidth),
          glossRight: cand.wordRight.clamp(0.0, maxWidth),
          glossTop: cand.lineTop,
          glossBottom: cand.lineBottom,
          wordLeft: cand.wordLeft,
          wordRight: cand.wordRight,
          lineTop: cand.lineTop,
          lineBottom: cand.lineBottom,
          englishInkTop: eInkTop,
          englishInkBottom: eInkBottom,
        ),
      );
      continue;
    }

    // 1. Vertical clearance check against previous line's descenders / underline / hit-box
    var resolvedTop = cand.glossTop ?? (cand.lineTop - 14.0);
    var resolvedBottom = cand.glossBottom ?? cand.lineTop;
    if (cand.minAllowedTop != null && resolvedTop < cand.minAllowedTop!) {
      final neededDown = cand.minAllowedTop! - resolvedTop;
      if (neededDown <= 1.4 && resolvedBottom + neededDown <= eInkTop - 0.5) {
        resolvedTop += neededDown;
        resolvedBottom += neededDown;
      } else {
        // Cannot place without intruding on upper line's descenders / underline
        continue;
      }
    }

    // 2. Build candidate label variants: full shortZh first, optional shortened fallback second
    final variants = <({String text, double width})>[
      (text: cand.gloss.shortZh, width: cand.glossWidth),
      if (cand.compactText != null &&
          cand.compactGlossWidth != null &&
          cand.compactGlossWidth! > 0 &&
          cand.compactGlossWidth! < cand.glossWidth)
        (text: cand.compactText!, width: cand.compactGlossWidth!),
    ];

    PlacedGlossBox? placedChoice;
    for (final variant in variants) {
      if (variant.width > maxWidth) {
        continue;
      }
      final left = _tryPlaceHorizontally(
        cand: cand,
        labelWidth: variant.width,
        maxWidth: maxWidth,
        minHorizontalGap: minHorizontalGap,
        sameLineTolerance: sameLineTolerance,
        acceptedOnLines: acceptedRegular,
      );
      if (left != null) {
        placedChoice = PlacedGlossBox(
          gloss: cand.gloss,
          displayText: variant.text,
          lineIndex: cand.lineIndex ?? 0,
          glossLeft: left,
          glossRight: left + variant.width,
          glossTop: resolvedTop,
          glossBottom: resolvedBottom,
          wordLeft: cand.wordLeft,
          wordRight: cand.wordRight,
          lineTop: cand.lineTop,
          lineBottom: cand.lineBottom,
          englishInkTop: eInkTop,
          englishInkBottom: eInkBottom,
        );
        break;
      }
    }

    if (placedChoice != null) {
      acceptedRegular.add(placedChoice);
    }
  }

  return <PlacedGlossBox>[...acceptedRegular, ...revisitBoxes]
    ..sort((a, b) => a.gloss.start.compareTo(b.gloss.start));
}

double? _tryPlaceHorizontally({
  required RawGlossCandidateBox cand,
  required double labelWidth,
  required double maxWidth,
  required double minHorizontalGap,
  required double sameLineTolerance,
  required List<PlacedGlossBox> acceptedOnLines,
}) {
  final effectiveWidth = labelWidth.clamp(0.0, maxWidth);
  final maxLeft = math.max(0.0, maxWidth - effectiveWidth);
  final idealLeft = (cand.wordCenter - effectiveWidth * 0.5).clamp(0.0, maxLeft);

  final sameLineNeighbors = acceptedOnLines.where((p) {
    if (cand.lineIndex != null) {
      return p.lineIndex == cand.lineIndex;
    }
    return (p.lineTop - cand.lineTop).abs() <= sameLineTolerance;
  }).toList(growable: false);

  bool hasCollision(double left) {
    final right = left + effectiveWidth;
    for (final p in sameLineNeighbors) {
      if (left < p.glossRight + minHorizontalGap &&
          right + minHorizontalGap > p.glossLeft) {
        return true;
      }
    }
    return false;
  }

  bool keepsWordPairing(double left) {
    if (cand.wordWidth <= 0 || effectiveWidth <= 0) return true;
    final right = left + effectiveWidth;
    final overlap =
        math.min(right, cand.wordRight) - math.max(left, cand.wordLeft);
    final minRequiredOverlap = math.min(cand.wordWidth, effectiveWidth) * 0.55;
    if (overlap < minRequiredOverlap) return false;
    final center = left + effectiveWidth * 0.5;
    return center >= cand.wordLeft - 2.0 && center <= cand.wordRight + 2.0;
  }

  // Priority 1: centered over word (clamped only for line start / line end margins)
  if (!hasCollision(idealLeft) && keepsWordPairing(idealLeft)) {
    return idealLeft;
  }

  // Priority 2: gentle bounded nudge away from adjacent difficult-word gloss
  final maxNudge = math.min(14.0, cand.wordWidth * 0.45);
  if (maxNudge <= 0.5) return null;

  final candidateLefts = <double>[];
  for (final n in sameLineNeighbors) {
    final nCenter = (n.glossLeft + n.glossRight) * 0.5;
    if (cand.wordCenter <= nCenter) {
      candidateLefts.add(n.glossLeft - minHorizontalGap - effectiveWidth);
    } else {
      candidateLefts.add(n.glossRight + minHorizontalGap);
    }
  }
  candidateLefts.sort(
    (a, b) => (a - idealLeft).abs().compareTo((b - idealLeft).abs()),
  );

  for (final rawNudged in candidateLefts) {
    final nudged = rawNudged.clamp(0.0, maxLeft);
    if ((nudged - idealLeft).abs() <= maxNudge &&
        keepsWordPairing(nudged) &&
        !hasCollision(nudged)) {
      return nudged;
    }
  }
  return null;
}
