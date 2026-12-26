import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:characters/characters.dart';
import 'package:crypto/crypto.dart';
import 'package:epubx/epubx.dart';
import 'package:html/parser.dart' as html;
import 'package:path/path.dart' as p;

import '../../../core/db/app_database.dart';
import '../../../core/storage/book_storage_paths.dart';
import 'txt_importer.dart';

typedef LegacyAnchor = ({
  String paragraphId,
  int index,
  int offset,
  String excerpt,
  double fraction,
});

/// Recreate the source units in a04b2e7 (1.2.9). They were 1,000 UTF-16
/// code units with a line break preferred after character 650. A unit is
/// neither a PDF page nor an index in the reflowed paragraph table.
abstract final class LegacyTextAnchors {
  static Future<Map<int, LegacyAnchor>> load(
    Book book,
    List<Paragraph> paragraphs,
  ) async {
    final source = BookStoragePaths.resolveFile(book.filePath);
    if (source == null ||
        !['.txt', '.epub'].contains(p.extension(source.path).toLowerCase()) ||
        !await source.exists()) {
      return const {};
    }
    return _read(source.path, book.contentHash, paragraphs);
  }

  static Future<Map<int, LegacyAnchor>> _read(
    String path,
    String? digest,
    List<Paragraph> paragraphs,
  ) => Isolate.run(() async {
    final bytes = await File(path).readAsBytes();
    if (digest != null &&
        digest.isNotEmpty &&
        sha256.convert(bytes).toString() != digest) {
      return <int, LegacyAnchor>{};
    }
    final text = path.toLowerCase().endsWith('.txt')
        ? TxtImporter.decodeTextBytes(bytes)
        : await _epubText(bytes);
    return match(text, paragraphs);
  });

  static Iterable<int> starts(String text) sync* {
    for (int start = 0; start < text.length;) {
      yield start;
      final end = start + 1000;
      if (end >= text.length) break;
      final split = text.lastIndexOf('\n', end);
      start = split >= start + 650 ? split + 1 : end;
    }
  }

  static final _nonBlank = RegExp(r'\S+');
  static final _spaces = RegExp(r'\s+');

  /// Match in reading order to disambiguate repeated lines. Source whitespace
  /// and removed chapter headings do not appear verbatim in the new reader.
  static Map<int, LegacyAnchor> match(String text, List<Paragraph> paragraphs) {
    final source = StringBuffer();
    final points = starts(text).iterator;
    var more = points.moveNext();
    final positions = <int>[];
    for (final token in _nonBlank.allMatches(text)) {
      if (source.isNotEmpty) source.write(' ');
      while (more && points.current < token.end) {
        positions.add(
          source.length +
              (points.current - token.start).clamp(0, token.end - token.start),
        );
        more = points.moveNext();
      }
      source.write(token.group(0));
    }
    final normalized = source.toString();
    final result = <int, LegacyAnchor>{};
    int cursor = 0, chunk = 0;
    for (final paragraph in paragraphs) {
      if (chunk >= positions.length) break;
      final line = paragraph.content.trim().replaceAll(_spaces, ' ');
      if (line.isEmpty) continue;
      final start = normalized.indexOf(line, cursor);
      if (start < 0) continue;
      cursor = start + line.length;
      while (chunk < positions.length && positions[chunk] < cursor) {
        final position = positions[chunk];
        final key = chunk++;
        // A short heading may precede the first body paragraph. Longer
        // unmatched passages are left for the user to re-anchor manually.
        if (position < start - 120) continue;
        final offset = _originalOffset(
          paragraph.content,
          (position - start).clamp(0, line.length - 1),
        );
        final remaining = paragraph.content.substring(offset);
        result[key] = (
          paragraphId: paragraph.id,
          index: paragraph.index,
          offset: offset,
          excerpt: String.fromCharCodes(remaining.runes.take(96)),
          fraction: offset / paragraph.content.length,
        );
      }
    }
    return result;
  }

  static int _originalOffset(String line, int offset) {
    var cursor = 0;
    for (final word in _nonBlank.allMatches(line)) {
      final length = word.end - word.start;
      if (offset < cursor + length) {
        final original = word.start + (offset - cursor).clamp(0, length);
        return CharacterRange.at(line, original).stringBeforeLength;
      }
      cursor += length + 1;
    }
    return 0;
  }

  /// Historical EPUB extraction prepended the title, author and NCX section
  /// names. Keep this isolated from the current spine-based importer.
  static Future<String> _epubText(Uint8List bytes) async {
    final book = await EpubReader.readBook(bytes);
    final output = StringBuffer();
    for (final label in [book.Title, book.Author]) {
      if (label?.trim().isNotEmpty == true) output.writeln(label!.trim());
    }
    if (output.isNotEmpty) output.writeln();
    void append(EpubChapter ch) {
      final title = ch.Title?.trim() ?? '';
      if (title.isNotEmpty) output.writeln('$title\n');
      final src = ch.HtmlContent?.trim() ?? '';
      if (src.isNotEmpty) {
        final document = html.parse(
          src
              .replaceAll(
                RegExp(r'<br\s*/?>|</li\s*>', caseSensitive: false),
                '\n',
              )
              .replaceAll(
                RegExp(r'</(?:p|div|h\d)\s*>', caseSensitive: false),
                '\n\n',
              ),
        );
        for (final node in document.querySelectorAll('script,style')) {
          node.remove();
        }
        final body =
            (document.body?.text ?? document.documentElement?.text ?? '')
                .replaceAll('\u00a0', ' ')
                .replaceAll('\r\n', '\n')
                .replaceAll('\r', '\n')
                .replaceAll(RegExp(r'\n{3,}'), '\n\n')
                .trim();
        if (body.isNotEmpty) output.writeln('$body\n\n');
      }
      for (final sub in ch.SubChapters ?? const <EpubChapter>[]) {
        append(sub);
      }
    }

    for (final ch in book.Chapters ?? const <EpubChapter>[]) {
      append(ch);
    }
    return output.toString().trimRight();
  }
}
