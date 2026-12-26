/// Use the same token boundaries and fallback inflections for lookup,
/// on-page annotations and batched personalization.
final RegExp wordTokenPattern = RegExp(r"[A-Za-z]+(?:['’-][A-Za-z]+)*");

String stripPossessive(String surface) {
  final normalized = surface.replaceAll('’', "'");
  // Strip possessive `'s` or `'` before lookup
  return normalized.endsWith("'s") || normalized.endsWith("'S")
      ? normalized.substring(0, normalized.length - 2)
      : (normalized.endsWith("'")
            ? normalized.substring(0, normalized.length - 1)
            : normalized);
}

Iterable<String> suffixCandidates(String word) sync* {
  final len = word.length;
  if (len <= 3) {
    return;
  }

  if (word.endsWith('ies') && len > 4) {
    yield '${word.substring(0, len - 3)}y';
  }
  if (word.endsWith('es') && len > 4) {
    yield word.substring(0, len - 2);
  }
  if (word.endsWith('s') && !word.endsWith('ss')) {
    yield word.substring(0, len - 1);
  }
  if (word.endsWith('ied') && len > 4) {
    yield '${word.substring(0, len - 3)}y';
  }
  if (word.endsWith('ed') && len > 4) {
    final stem = word.substring(0, len - 2);
    yield stem;
    yield '${stem}e';
    if (stem.length >= 3 &&
        stem.codeUnitAt(stem.length - 1) == stem.codeUnitAt(stem.length - 2)) {
      yield stem.substring(0, stem.length - 1);
    }
  }
  if (word.endsWith('ing') && len > 5) {
    final stem = word.substring(0, len - 3);
    yield stem;
    yield '${stem}e';
    if (stem.length >= 3 &&
        stem.codeUnitAt(stem.length - 1) == stem.codeUnitAt(stem.length - 2)) {
      yield stem.substring(0, stem.length - 1);
    }
  }
  if (word.endsWith('ier') && len > 4) {
    yield '${word.substring(0, len - 3)}y';
  }
  if (word.endsWith('iest') && len > 5) {
    yield '${word.substring(0, len - 4)}y';
  }
  if (word.endsWith('er') && len > 4) {
    final stem = word.substring(0, len - 2);
    yield stem;
    yield '${stem}e';
  }
  if (word.endsWith('est') && len > 5) {
    final stem = word.substring(0, len - 3);
    yield stem;
    yield '${stem}e';
  }
}
