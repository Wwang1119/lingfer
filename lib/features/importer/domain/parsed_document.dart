import 'dart:typed_data';

class ParsedChapter {
  const ParsedChapter({
    required this.title,
    required this.paragraphs,
  });

  final String title;
  final List<String> paragraphs;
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
