/// Always return the original ordinal in the book. This also works when
/// headings repeat or the file's printed page numbers are discontinuous.
class ReaderChapterIndex {
  ReaderChapterIndex(Iterable<String> titles)
    : _titles = titles.map(_normalize).toList(growable: false);
  final List<String> _titles;

  static final _spaces = RegExp(r'\s+');
  static final _wideDigit = RegExp('[０-９]');
  static String _normalize(String text) => text
      .trim()
      .toLowerCase()
      .replaceAll('＃', '#')
      .replaceAll(_spaces, ' ')
      .replaceAllMapped(
        _wideDigit,
        (m) => String.fromCharCode(m[0]!.codeUnitAt(0) - 0xfee0),
      );

  /// A bare ordinal may also occur in a chapter title (including page
  /// numbers in scans). #n explicitly selects the nth entry.
  List<int> match(String input) {
    final query = _normalize(input);
    final exact = query.startsWith('#');
    final digits = exact ? query.substring(1) : query;
    final number = RegExp(r'^\d+$').hasMatch(digits)
        ? int.tryParse(digits)
        : null;
    final index = number != null && number > 0 && number <= _titles.length
        ? number - 1
        : null;
    if (exact && number != null) return [?index];
    final words = query.split(' ');
    return [
      ?index,
      for (var i = 0; i < _titles.length; i++)
        if (i != index && (query.isEmpty || words.every(_titles[i].contains)))
          i,
    ];
  }
}
