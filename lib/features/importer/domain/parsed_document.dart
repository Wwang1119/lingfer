import 'dart:typed_data';

class ParsedChapter {
  const ParsedChapter({
    required this.title,
    required this.paragraphs,
    this.sourcePdfPages,
  });

  final String title;
  final List<String> paragraphs;

  /// Parallel to paragraphs for PDF imports. Missing on older text-only books.
  final List<int>? sourcePdfPages;
}

class ParsedDocument {
  const ParsedDocument({
    required this.title,
    required this.author,
    required this.chapters,
    this.coverBytes,
  });

  final String title;
  final String author;
  final List<ParsedChapter> chapters;
  final Uint8List? coverBytes;

  int get totalParagraphCount =>
      chapters.fold<int>(0, (sum, ch) => sum + ch.paragraphs.length);
}
