import 'dart:convert';
import 'dart:typed_data';

import 'package:fast_gbk/fast_gbk.dart';

import '../../../core/errors/app_error.dart';
import '../domain/parsed_document.dart';

/// Parses UTF-8 or GBK plain text into [ParsedDocument] (`T2.1`).
abstract final class TxtImporter {
  static final RegExp _chapterHeadingRegex = RegExp(
    r'^(?:Chapter|CHAPTER|Part|PART|Book|BOOK)\s+[0-9IVXLCDM]+\b.*$|^第[零一二三四五六七八九十百千0-9]+\s*[章节回部篇卷].*$',
  );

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
    // Strip UTF-8 BOM if present
    final stripped = (bytes.length >= 3 &&
            bytes[0] == 0xEF &&
            bytes[1] == 0xBB &&
            bytes[2] == 0xBF)
        ? Uint8List.sublistView(bytes, 3)
        : bytes;

    try {
      return utf8.decode(stripped, allowMalformed: false);
    } on FormatException {
      return gbk.decode(stripped, allowMalformed: true);
    }
  }

  static ParsedDocument parseString(
    String rawText, {
    required String fallbackTitle,
  }) {
    final normalized = rawText.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final rawBlocks = normalized.split(RegExp(r'\n\s*\n'));

    final paragraphs = <String>[];
    for (final block in rawBlocks) {
      final cleaned = block
          .split('\n')
          .map((line) => line.trim())
          .where((line) => line.isNotEmpty)
          .join(' ');
      if (cleaned.isNotEmpty) {
        paragraphs.add(cleaned);
      }
    }

    if (paragraphs.isEmpty) {
      throw const LingferError(
        kind: LingferErrorKind.corruptedFile,
        userMessage: '这个 TXT 文件中没有可阅读的文字段落。换一个文件试试？',
      );
    }

    final chapters = _segmentIntoChapters(paragraphs);
    return ParsedDocument(
      title: fallbackTitle,
      author: 'Imported Text',
      chapters: chapters,
    );
  }

  static List<ParsedChapter> _segmentIntoChapters(List<String> paragraphs) {
    final headingIndices = <int>[];
    for (var i = 0; i < paragraphs.length; i++) {
      final p = paragraphs[i];
      if (p.length <= 100 && _chapterHeadingRegex.hasMatch(p)) {
        headingIndices.add(i);
      }
    }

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
