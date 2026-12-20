final RegExp _extractorWordRe = RegExp(r"[A-Za-z]+(?:['’-][A-Za-z]+)*");

const Set<String> _commonAbbreviations = <String>{
  'mr',
  'mrs',
  'ms',
  'dr',
  'prof',
  'st',
  'jr',
  'sr',
  'vs',
  'etc',
  'no',
  'fig',
  'figs',
  'al',
  'et',
  'e',
  'g',
  'i',
  'cf',
  'ca',
  'eq',
  'eqs',
  'sec',
  'vol',
  'pp',
  'ch',
  'ref',
  'refs',
  'inc',
  'co',
  'ltd',
  'approx',
  'dept',
  'univ',
  'ed',
  'eds',
  'trans',
};

const Set<String> _preservedCompoundPrefixes = <String>{
  'state',
  'self',
  'well',
  'non',
  'pre',
  'post',
  'co',
  'multi',
  'cross',
  'high',
  'low',
  'end',
  'fine',
  'real',
  'long',
  'short',
  'two',
  'three',
  'one',
  'to',
  'of',
  'in',
  'on',
  'the',
};

/// Joins soft PDF/column line-break hyphenations (e.g. `signifi-\ncant` ->
/// `significant`) while keeping real hyphenated compounds (`state-of-\nthe-art`)
/// and collapsing single line wraps into clean spaces (`L1`).
String normalizeExtractedSentence(String raw) {
  if (raw.trim().isEmpty) return '';
  final healed = raw.replaceAllMapped(
    RegExp(r'([A-Za-z]{2,})-\r?\n\s*([a-z]{2,})'),
    (m) {
      final left = m.group(1)!;
      final right = m.group(2)!;
      final precededByHyphen = m.start > 0 && raw[m.start - 1] == '-';
      if (precededByHyphen ||
          _preservedCompoundPrefixes.contains(left.toLowerCase())) {
        return '$left-$right';
      }
      return '$left$right';
    },
  );
  return healed.replaceAll(RegExp(r'\s+'), ' ').trim();
}

bool _isRealSentenceTerminator(String text, int index) {
  final ch = text[index];
  if (ch == '!' || ch == '?') {
    return true;
  }
  if (ch == '\n') {
    if (index + 1 < text.length && text[index + 1] == '\n') return true;
    if (index > 0 && text[index - 1] == '\n') return true;
    return false;
  }
  if (ch != '.') {
    return false;
  }
  if (index > 0 &&
      index + 1 < text.length &&
      text.codeUnitAt(index - 1) >= 48 &&
      text.codeUnitAt(index - 1) <= 57 &&
      text.codeUnitAt(index + 1) >= 48 &&
      text.codeUnitAt(index + 1) <= 57) {
    return false;
  }
  if (index >= 2 && text[index - 2] == '.') {
    return false;
  }
  var wStart = index;
  while (wStart > 0 && _extractorWordRe.hasMatch(text[wStart - 1])) {
    wStart--;
  }
  final prevWord = text.substring(wStart, index);
  if (prevWord.length == 1 &&
      ((prevWord.codeUnitAt(0) >= 65 && prevWord.codeUnitAt(0) <= 90) ||
          prevWord == 'p')) {
    return false;
  }
  if (_commonAbbreviations.contains(prevWord.toLowerCase())) {
    return false;
  }
  return true;
}

/// Extracts the enclosing sentence around [offset] within [paragraph],
/// preserving abbreviations (`Mr.`, `O. Henry`, `e.g.`, `et al.`) and healing
/// soft line-break hyphenation (`A1` & `L1`).
String extractSentenceAroundOffset(String paragraph, int offset) {
  final trimmedPara = paragraph.trim();
  if (trimmedPara.isEmpty) {
    return '';
  }
  final clamped = offset.clamp(0, paragraph.length - 1);
  var start = 0;
  for (var i = clamped - 1; i >= 0; i--) {
    if (_isRealSentenceTerminator(paragraph, i)) {
      start = i + 1;
      break;
    }
  }
  var end = paragraph.length;
  for (var i = clamped; i < paragraph.length; i++) {
    if (_isRealSentenceTerminator(paragraph, i)) {
      end = i + 1;
      break;
    }
  }
  final candidate = normalizeExtractedSentence(paragraph.substring(start, end));
  final wordCount = _extractorWordRe.allMatches(candidate).length;
  if (wordCount >= 3) {
    return candidate;
  }
  final paraWords = _extractorWordRe.allMatches(trimmedPara).length;
  if (paraWords > wordCount) {
    if (trimmedPara.length <= 220) {
      return normalizeExtractedSentence(trimmedPara);
    }
    final winStart = (clamped - 90).clamp(0, paragraph.length);
    final winEnd = (clamped + 110).clamp(0, paragraph.length);
    return normalizeExtractedSentence(paragraph.substring(winStart, winEnd));
  }
  return candidate;
}
