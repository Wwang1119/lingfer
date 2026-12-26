import 'dart:convert';
import 'dart:typed_data';

import 'package:fast_gbk/fast_gbk.dart';

import '../../../core/errors/app_error.dart';
import '../domain/parsed_document.dart';
import 'document_format.dart';

/// Parses UTF-8, BOM-marked UTF-16, or GBK plain text into [ParsedDocument] (`T2.1`).
abstract final class TxtImporter {
  static final _chapterHeadingRegex = RegExp(
    r'^(?:(?:Chapter|Part|Book)\s+(?:[0-9]+|[IVXLCDM]+)\b|'
    r'第\s*[〇零一二三四五六七八九十百千万两0-9０-９]+\s*[章节回部篇卷])',
    caseSensitive: false,
  );

  // Avoid silently promoting ordinary prose such as "Book I read last year."
  // to a chapter title and omitting it from the reader.
  static final _sentenceEnd = RegExp(r'[。！？.!?][”’"]?$');

  static bool _isHeading(String line) {
    if (line.length > 100) return false;
    final heading = _chapterHeadingRegex.firstMatch(line);
    if (heading == null) return false;
    final tail = line.substring(heading.end).trim();
    return tail.length <= 1 || !_sentenceEnd.hasMatch(tail);
  }

  static const int fallbackParagraphsPerChapter = 50;

  static ParsedDocument parseBytes(
    Uint8List bytes, {
    required String fallbackTitle,
  }) {
    if (bytes.isEmpty) {
      throw const LingferError(
        kind: LingferErrorKind.corruptedFile,
        userMessage: '这个 TXT 文件是空的。换一个有正文的文件试试？',
      );
    }

    final decoded = decodeTextBytes(bytes);
    return parseString(decoded, fallbackTitle: fallbackTitle);
  }

  static String decodeTextBytes(Uint8List bytes) {
    final order = DocumentFormat.utf16Order(bytes);
    if (order != null) return _decodeUtf16(bytes, order);
    if (bytes.contains(0)) throw _invalidText;
    // Strip UTF-8 BOM if present
    final stripped =
        (bytes.length >= 3 &&
            bytes[0] == 0xEF &&
            bytes[1] == 0xBB &&
            bytes[2] == 0xBF)
        ? Uint8List.sublistView(bytes, 3)
        : bytes;

    try {
      return utf8.decode(stripped);
    } on FormatException {
      if (stripped.length != bytes.length) throw _invalidText;
      try {
        return gbk.decode(stripped, allowMalformed: false);
      } on FormatException {
        throw _invalidText;
      }
    }
  }

  static const _invalidText = LingferError(
    kind: LingferErrorKind.corruptedFile,
    userMessage: '无法完整读取 TXT。请使用 UTF-8、GBK 或带字节序标记的 UTF-16 保存后重试。',
  );

  static String _decodeUtf16(Uint8List bytes, Endian order) {
    if (bytes.length.isOdd) throw _invalidText;
    final view = ByteData.sublistView(bytes);
    final text = StringBuffer();
    bool waitingForLow = false;
    for (var i = 2; i < bytes.length; i += 2) {
      final unit = view.getUint16(i, order);
      final low = unit >= 0xdc00 && unit <= 0xdfff;
      if (unit == 0 || low != waitingForLow) throw _invalidText;
      waitingForLow = unit >= 0xd800 && unit <= 0xdbff;
      text.writeCharCode(unit);
    }
    if (waitingForLow) throw _invalidText;
    return text.toString();
  }

  static ParsedDocument parseString(
    String rawText, {
    required String fallbackTitle,
    bool recognizeHeadings = true,
  }) {
    final paragraphs = <String>[];
    final headingIndices = <int>[];
    final lines = StringBuffer();
    void finishBlock() {
      if (lines.isEmpty) return;
      paragraphs.add(lines.toString());
      lines.clear();
    }

    // A heading only owns its physical line. Some exports have no blank
    // lines at all around their headings. Preserve both neighboring blocks.
    for (final raw in LineSplitter.split(rawText)) {
      final line = raw.trim();
      if (line.isEmpty) {
        finishBlock();
      } else if (recognizeHeadings && _isHeading(line)) {
        finishBlock();
        headingIndices.add(paragraphs.length);
        paragraphs.add(line);
      } else {
        if (lines.isNotEmpty) lines.write(' ');
        lines.write(line);
      }
    }
    finishBlock();

    if (paragraphs.isEmpty) {
      throw const LingferError(
        kind: LingferErrorKind.corruptedFile,
        userMessage: '这个 TXT 文件中没有可阅读的文字段落。换一个文件试试？',
      );
    }

    final chapters = _segmentIntoChapters(paragraphs, headingIndices);
    return ParsedDocument(
      title: fallbackTitle,
      author: 'Imported Text',
      chapters: chapters,
    );
  }

  static List<ParsedChapter> _segmentIntoChapters(
    List<String> paragraphs,
    List<int> headingIndices,
  ) {
    if (headingIndices.isNotEmpty) {
      final chapters = <ParsedChapter>[];
      if (headingIndices.first > 0) {
        chapters.add(
          ParsedChapter(
            title: 'Preface',
            paragraphs: paragraphs.sublist(0, headingIndices.first),
          ),
        );
      }
      for (var h = 0; h < headingIndices.length; h++) {
        final start = headingIndices[h];
        final end = h + 1 < headingIndices.length
            ? headingIndices[h + 1]
            : paragraphs.length;
        final title = paragraphs[start];
        final body = start + 1 < end
            ? paragraphs.sublist(start + 1, end)
            : <String>[paragraphs[start]];
        chapters.add(ParsedChapter(title: title, paragraphs: body));
      }
      return chapters;
    }

    // Fallback: slice every 50 paragraphs into a chapter (`T2.1` rule 3)
    final chunked = <ParsedChapter>[];
    var chapterNum = 1;
    for (var i = 0; i < paragraphs.length; i += fallbackParagraphsPerChapter) {
      final end = (i + fallbackParagraphsPerChapter < paragraphs.length)
          ? i + fallbackParagraphsPerChapter
          : paragraphs.length;
      chunked.add(
        ParsedChapter(
          title: 'Part $chapterNum',
          paragraphs: paragraphs.sublist(i, end),
        ),
      );
      chapterNum++;
    }
    return chunked;
  }
}
