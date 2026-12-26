import 'dart:math' as math;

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

const _endings = '.!?;。！？；';
const _closing = "”’」』）】》»)]}\"'";
final _abbreviation = RegExp(
  r'(?:^|[^a-z])([a-z]+(?:\.[a-z]+)*\.)$',
  caseSensitive: false,
);
final _initial = RegExp(r'(?:^|[^A-Za-z])(?:[A-Z]\.)+$');

bool _stopsAt(String text, int index) {
  final ch = text[index];
  if (!_endings.contains(ch)) return false;
  if (ch != '.') return true;
  final next = index + 1;
  if (next < text.length) {
    final n = text.codeUnitAt(next);
    // A decimal, leading fractional part, DOI or internal period in i.e.
    if (n >= 48 && n <= 57) return false;
    if (index > 0 && _isLetter(n) && _isLetter(text.codeUnitAt(index - 1))) {
      return false;
    }
  }
  final tail = text.substring(math.max(0, next - 16), next);
  final token = _abbreviation.firstMatch(tail)?[1]?.toLowerCase();
  if (token != null && _commonAbbrevs.contains(token)) return false;
  if (_initial.hasMatch(tail) && next < text.length) {
    var i = next;
    while (i < text.length &&
        (text[i] == ' ' || text[i] == '\t' || text[i] == '\n')) {
      i++;
    }
    // A capital followed by a surname, e.g. J. Smith or J. K. Smith.
    if (i < text.length &&
        text.codeUnitAt(i) >= 65 &&
        text.codeUnitAt(i) <= 90) {
      return false;
    }
  }
  return true;
}

bool _isLetter(int n) => (n >= 65 && n <= 90) || (n >= 97 && n <= 122);

int _withClosers(String text, int end) {
  while (end < text.length &&
      (_closing.contains(text[end]) || _endings.contains(text[end]))) {
    end++;
  }
  return end;
}

/// A UTF-16 word offset is supplied by the page layout. Return the source
/// sentence, retaining punctuation and never entering another paragraph.
String pdfSentenceAt(String text, int wordStart, int wordEnd) {
  var from = wordStart;
  while (from > 0) {
    final previous = from - 1;
    if (text[previous] == '\n' && previous > 0 && text[previous - 1] == '\n') {
      break;
    }
    if (_stopsAt(text, previous)) {
      from = math.min(wordStart, _withClosers(text, from));
      break;
    }
    from--;
  }
  var end = wordEnd;
  if (end > 0 && _stopsAt(text, end - 1)) {
    end = _withClosers(text, end);
  } else {
    while (end < text.length) {
      if (text[end] == '\n' && end + 1 < text.length && text[end + 1] == '\n') {
        break;
      }
      if (_stopsAt(text, end)) {
        end = _withClosers(text, end + 1);
        break;
      }
      end++;
    }
  }
  return text.substring(from, end);
}
