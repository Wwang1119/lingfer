import '../../lexicon/domain/lexicon_models.dart';

class RawGlossCandidateBox {
  const RawGlossCandidateBox({
    required this.gloss,
    required this.wordLeft,
    required this.wordRight,
    required this.lineTop,
    required this.lineBottom,
    required this.glossWidth,
  });

  final WordGloss gloss;
  final double wordLeft;
  final double wordRight;
  double get wordCenter => (wordLeft + wordRight) * 0.5;
  final double lineTop;
  final double lineBottom;
  final double glossWidth;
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
  });

  final WordGloss gloss;
  final double glossLeft;
  final double glossRight;
  final double wordLeft;
  final double wordRight;
  final double lineTop;
  final double lineBottom;
}

/// Resolves non-overlapping gloss placements clamped inside `[0, maxWidth]`
/// strictly following `docs/PLAN.md` Section 5 ("注释排版的硬规则").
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
    if (cand.gloss.kind == GlossKind.revisit) {
      revisitBoxes.add(
        PlacedGlossBox(
          gloss: cand.gloss,
          glossLeft: cand.wordLeft.clamp(0.0, maxWidth),
          glossRight: cand.wordRight.clamp(0.0, maxWidth),
          wordLeft: cand.wordLeft,
          wordRight: cand.wordRight,
          lineTop: cand.lineTop,
          lineBottom: cand.lineBottom,
        ),
      );
      continue;
    }

    final effectiveWidth = cand.glossWidth.clamp(0.0, maxWidth);
    final idealLeft = cand.wordCenter - effectiveWidth * 0.5;
    final clampedLeft =
        idealLeft.clamp(0.0, (maxWidth - effectiveWidth).clamp(0.0, maxWidth));
    final clampedRight = clampedLeft + effectiveWidth;

    final collides = acceptedRegular.any((placed) {
      final onSameLine =
          (placed.lineTop - cand.lineTop).abs() <= sameLineTolerance;
      if (!onSameLine) {
        return false;
      }
      return clampedLeft < (placed.glossRight + minHorizontalGap) &&
          (clampedRight + minHorizontalGap) > placed.glossLeft;
    });

    if (!collides) {
      acceptedRegular.add(
        PlacedGlossBox(
          gloss: cand.gloss,
          glossLeft: clampedLeft,
          glossRight: clampedRight,
          wordLeft: cand.wordLeft,
          wordRight: cand.wordRight,
          lineTop: cand.lineTop,
          lineBottom: cand.lineBottom,
        ),
      );
    }
  }

  return <PlacedGlossBox>[...acceptedRegular, ...revisitBoxes]
    ..sort((a, b) => a.gloss.start.compareTo(b.gloss.start));
}
