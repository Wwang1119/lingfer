import 'parsed_document.dart';

/// Pure-Dart academic PDF text reflow engine (`T4.1`).
///
/// Rules implemented:
/// 1. Strips repeating headers and footers across pages + standalone page numbers.
/// 2. Rejoins hyphenated line wraps (`experi-\nmental` -> `experimental`).
/// 3. Merges wrapped lines into natural paragraphs.
/// 4. Segments into chapters on numbered academic headings (`1 Introduction`, etc.).
abstract final class PdfReflowEngine {
  static final RegExp _pageNumberOnlyRegex = RegExp(
    r'^(?:[-–—]?\s*\d{1,4}\s*[-–—]?|Page\s+\d+(?:\s+of\s+\d+)?|\[\d+\])$',
    caseSensitive: false,
  );

  static final RegExp _sectionHeadingRegex = RegExp(
    r'^(?:Abstract|ABSTRACT|References|REFERENCES|Acknowledgments?|Appendix(?:\s+[A-Z0-9]+)?|'
    r'(?:\d+(?:\.\d+){0,2}|[IVX]{1,4})\.?\s+[A-Z][A-Za-z0-9 ,:\-–—()]{2,80})$',
  );

  static final RegExp _captionRegex = RegExp(
    r'^(?:(?:fig(?:ure)?|table|chart|scheme)\.?\s*[A-Z]?\d+|[图表圖]\s*\d+)',
    caseSensitive: false,
  );

  static final RegExp _sentenceTerminalRegex = RegExp(r'[.!?:"”’)\]]$');

  static ParsedDocument reflowPages({
    required List<String> rawPages,
    required String fallbackTitle,
    String fallbackAuthor = 'PDF Document',
  }) {
    final pageLines = rawPages
        .map(
          (page) => page
              .replaceAll('\r\n', '\n')
              .replaceAll('\r', '\n')
              .split('\n')
              .map((l) => l.trim())
              .toList(),
        )
        .toList();

    final repeatedHeadersFooters = _detectRepeatedRunningLines(pageLines);

    final paragraphs = <({String text, int page})>[];
    for (final (page, lines) in pageLines.indexed) {
      final cleanedLines = <String>[];
      final nonEmptyIndices = <int>[
        for (var i = 0; i < lines.length; i++)
          if (lines[i].isNotEmpty) i,
      ];
      if (nonEmptyIndices.isEmpty) {
        continue;
      }
      final firstIdx = nonEmptyIndices.first;
      final lastIdx = nonEmptyIndices.last;

      for (var i = 0; i < lines.length; i++) {
        final ln = lines[i];
        if (ln.isEmpty) {
          cleanedLines.add('');
          continue;
        }
        if ((i == firstIdx || i == lastIdx) &&
            (_pageNumberOnlyRegex.hasMatch(ln) ||
                firstIdx != lastIdx &&
                    repeatedHeadersFooters.contains(_normalizeHeaderKey(ln)))) {
          continue;
        }
        cleanedLines.add(ln);
      }
      for (final text in _mergeLinesIntoParagraphs(cleanedLines)) {
        paragraphs.add((text: text, page: page));
      }
    }

    final chapters = _segmentAcademicSections(paragraphs);

    return ParsedDocument(
      title: fallbackTitle,
      author: fallbackAuthor,
      chapters: chapters.isEmpty
          ? <ParsedChapter>[
              ParsedChapter(
                title: '扫描页',
                paragraphs: List.filled(rawPages.length, ''),
                sourcePdfPages: List.generate(rawPages.length, (i) => i),
              ),
            ]
          : chapters,
    );
  }

  static Set<String> _detectRepeatedRunningLines(List<List<String>> pageLines) {
    if (pageLines.length < 3) {
      return const <String>{};
    }
    final counts = <String, int>{};
    for (final lines in pageLines) {
      final nonEmpty = lines.where((l) => l.isNotEmpty).toList();
      // A one-line page may be a short result, caption or a full slide.
      // Repetition alone does not identify a running header in that case.
      if (nonEmpty.length < 2) continue;
      final candidates = <String>{nonEmpty.first, nonEmpty.last};
      for (final c in candidates) {
        if (c.length <= 90 &&
            !_sentenceTerminalRegex.hasMatch(c) &&
            !_sectionHeadingRegex.hasMatch(c) &&
            !_captionRegex.hasMatch(c)) {
          final key = _normalizeHeaderKey(c);
          counts[key] = (counts[key] ?? 0) + 1;
        }
      }
    }
    final threshold = (pageLines.length * 0.5).ceil();
    return <String>{
      for (final entry in counts.entries)
        if (entry.value >= threshold && entry.key.isNotEmpty) entry.key,
    };
  }

  static String _normalizeHeaderKey(String line) {
    return line.trim().toLowerCase();
  }

  static List<String> _mergeLinesIntoParagraphs(List<String> lines) {
    final paragraphs = <String>[];
    final current = StringBuffer();

    void flush() {
      final text = current.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
      if (text.isNotEmpty) {
        paragraphs.add(text);
      }
      current.clear();
    }

    for (final line in lines) {
      if (line.isEmpty) {
        flush();
        continue;
      }

      if (_captionRegex.hasMatch(line)) {
        flush();
        current.write(line);
        if (_sentenceTerminalRegex.hasMatch(line)) flush();
        continue;
      }

      if (_sectionHeadingRegex.hasMatch(line)) {
        flush();
        paragraphs.add(line);
        continue;
      }

      if (current.isEmpty) {
        current.write(line);
        continue;
      }

      final prev = current.toString();
      // De-hyphenate end-of-line word break when next line starts with lowercase
      if (prev.endsWith('-') &&
          prev.length >= 2 &&
          _isAsciiLetter(prev.codeUnitAt(prev.length - 2)) &&
          _isLowercaseAscii(line.codeUnitAt(0))) {
        final withoutHyphen = prev.substring(0, prev.length - 1);
        current
          ..clear()
          ..write(withoutHyphen)
          ..write(line);
      } else {
        current
          ..write(' ')
          ..write(line);
      }

      // Heuristic paragraph break if short line ends with sentence punctuation
      if (line.length < 52 && _sentenceTerminalRegex.hasMatch(line)) {
        flush();
      }
    }

    flush();
    return paragraphs;
  }

  static List<ParsedChapter> _segmentAcademicSections(
    List<({String text, int page})> paragraphs,
  ) {
    if (paragraphs.isEmpty) {
      return const <ParsedChapter>[];
    }

    final chapters = <ParsedChapter>[];
    var currentTitle = 'Overview';
    var currentBody = <String>[];
    var pages = <int>[];

    void finishChapter() {
      if (currentBody.isEmpty) return;
      chapters.add(
        ParsedChapter(
          title: currentTitle,
          paragraphs: currentBody,
          sourcePdfPages: pages,
        ),
      );
      currentBody = <String>[];
      pages = <int>[];
    }

    for (final p in paragraphs) {
      if (_sectionHeadingRegex.hasMatch(p.text)) {
        finishChapter();
        currentTitle = p.text;
      } else {
        currentBody.add(p.text);
        pages.add(p.page);
      }
    }
    finishChapter();
    return chapters;
  }

  static bool _isAsciiLetter(int c) =>
      (c >= 65 && c <= 90) || (c >= 97 && c <= 122);

  static bool _isLowercaseAscii(int c) => c >= 97 && c <= 122;
}
