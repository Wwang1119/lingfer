import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:epubx/epubx.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:path/path.dart' as p;

import '../../../core/errors/app_error.dart';
import '../domain/parsed_document.dart';

/// Parses EPUB bytes into [ParsedDocument] along spine reading order (`T2.1`).
abstract final class EpubImporter {
  static const Set<String> _blockTags = <String>{
    'p',
    'h1',
    'h2',
    'h3',
    'h4',
    'h5',
    'h6',
    'li',
    'blockquote',
  };

  /// Inspect central directory metadata before epubx decompresses the book.
  /// Container metadata is mandatory, even if the filename ends in ".epub".
  static void validatePackage(Uint8List bytes) {
    const invalid = LingferError(
      kind: LingferErrorKind.unsupportedFormat,
      userMessage: '无法识别 EPUB 目录。请选择有效的 EPUB、PDF 或 TXT 文件。',
    );
    const tooLarge = LingferError(
      kind: LingferErrorKind.inputTooLong,
      userMessage: '这本 EPUB 解压后太大，建议拆分章节或压缩插图后再导入。',
    );
    try {
      final directory = ZipDirectory.read(InputStream(bytes));
      if (directory.fileHeaders.length > 30000) throw tooLarge;
      var total = 0;
      var foundContainer = false;
      for (final entry in directory.fileHeaders) {
        final size = entry.uncompressedSize;
        final name = entry.filename;
        if (size == null ||
            size < 0 ||
            entry.file?.filename != name ||
            name.startsWith('/') ||
            name.split('/').contains('..') ||
            ((entry.externalFileAttributes ?? 0) >> 16) & 0xf000 == 0xa000 ||
            const {
              'word/document.xml',
              'ppt/presentation.xml',
              'xl/workbook.xml',
            }.contains(name)) {
          throw invalid;
        }
        total += size;
        if (size > 128 * 1024 * 1024 || total > 384 * 1024 * 1024) {
          throw tooLarge;
        }
        if (name == 'META-INF/container.xml') foundContainer = true;
      }
      if (!foundContainer) throw invalid;
    } on LingferError {
      rethrow;
    } catch (_) {
      throw invalid;
    }
  }

  static Future<ParsedDocument> parseBytes(
    Uint8List bytes, {
    String fallbackTitle = 'Untitled',
  }) async {
    validatePackage(bytes);
    final EpubBook book;
    try {
      book = await EpubReader.readBook(bytes);
    } catch (err) {
      throw LingferError(
        kind: LingferErrorKind.corruptedFile,
        userMessage: '这本 EPUB 打不开，可能是文件已损坏或受 DRM 保护。换一个文件试试？',
        cause: err,
      );
    }

    final title = (book.Title ?? '').trim().isNotEmpty
        ? book.Title!.trim()
        : fallbackTitle;
    final author = (book.Author ?? '').trim().isNotEmpty
        ? book.Author!.trim()
        : 'Unknown Author';

    final coverBytes = _extractCoverBytes(book);
    final htmlMap = _buildHtmlMap(book);
    final tocTitleMap = _buildTocTitleMap(book.Chapters);

    final chapters = <ParsedChapter>[];
    final spineItems =
        book.Schema?.Package?.Spine?.Items ?? const <EpubSpineItemRef>[];
    final manifestItems =
        book.Schema?.Package?.Manifest?.Items ?? const <EpubManifestItem>[];
    final idToHref = <String, String>{
      for (final item in manifestItems)
        if (item.Id != null && item.Href != null) item.Id!: item.Href!,
    };

    var fallbackIdx = 1;
    for (final spine in spineItems) {
      final href = spine.IdRef != null ? idToHref[spine.IdRef!] : null;
      if (href == null) {
        continue;
      }
      final rawHtml = _lookupHtml(htmlMap, href);
      if (rawHtml == null || rawHtml.trim().isEmpty) {
        continue;
      }
      final extracted = extractParagraphsFromHtml(rawHtml);
      if (extracted.paragraphs.isEmpty) {
        continue;
      }
      final chapterTitle =
          tocTitleMap[_normalizeHref(href)] ??
          extracted.firstHeading ??
          'Chapter $fallbackIdx';
      chapters.add(
        ParsedChapter(title: chapterTitle, paragraphs: extracted.paragraphs),
      );
      fallbackIdx++;
    }

    // Fallback when spine metadata is incomplete
    if (chapters.isEmpty && htmlMap.isNotEmpty) {
      for (final entry in htmlMap.entries) {
        final extracted = extractParagraphsFromHtml(entry.value);
        if (extracted.paragraphs.isEmpty) {
          continue;
        }
        chapters.add(
          ParsedChapter(
            title: extracted.firstHeading ?? 'Chapter $fallbackIdx',
            paragraphs: extracted.paragraphs,
          ),
        );
        fallbackIdx++;
      }
    }

    if (chapters.isEmpty) {
      throw const LingferError(
        kind: LingferErrorKind.corruptedFile,
        userMessage: '这本 EPUB 未检出可阅读的英文正文内容。换一个文件试试？',
      );
    }

    return ParsedDocument(
      title: title,
      author: author,
      chapters: chapters,
      coverBytes: coverBytes,
    );
  }

  static ({String? firstHeading, List<String> paragraphs})
  extractParagraphsFromHtml(String rawHtml) {
    final doc = html_parser.parse(rawHtml);
    final body = doc.body;
    if (body == null) {
      return (firstHeading: null, paragraphs: const <String>[]);
    }

    String? firstHeading;
    final paragraphs = <String>[];

    void walk(dom.Node node) {
      if (node is dom.Element) {
        final tag = node.localName?.toLowerCase() ?? '';
        if (tag == 'script' || tag == 'style' || tag == 'nav') {
          return;
        }
        if (_blockTags.contains(tag)) {
          final hasNestedBlock = node.children.any(
            (child) => _blockTags.contains(child.localName?.toLowerCase()),
          );
          if (!hasNestedBlock) {
            final text = _cleanWhitespace(node.text);
            if (text.isNotEmpty) {
              if (firstHeading == null && tag.startsWith('h')) {
                firstHeading = text;
              }
              paragraphs.add(text);
            }
            return;
          }
        }
      }
      for (final child in node.nodes) {
        walk(child);
      }
    }

    walk(body);
    if (paragraphs.isEmpty) {
      final fallback = _cleanWhitespace(body.text);
      if (fallback.isNotEmpty) {
        paragraphs.add(fallback);
      }
    }
    return (firstHeading: firstHeading, paragraphs: paragraphs);
  }

  static String _cleanWhitespace(String text) {
    return text.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static Map<String, String> _buildHtmlMap(EpubBook book) {
    final out = <String, String>{};
    final htmlFiles = book.Content?.Html;
    if (htmlFiles == null) {
      return out;
    }
    for (final entry in htmlFiles.entries) {
      final content = entry.value.Content;
      if (content != null) {
        out[_normalizeHref(entry.key)] = content;
      }
    }
    return out;
  }

  static String? _lookupHtml(Map<String, String> htmlMap, String href) {
    final norm = _normalizeHref(href);
    if (htmlMap.containsKey(norm)) {
      return htmlMap[norm];
    }
    final base = p.basename(norm);
    for (final entry in htmlMap.entries) {
      if (entry.key.endsWith('/$base') || entry.key == base) {
        return entry.value;
      }
    }
    return null;
  }

  static Map<String, String> _buildTocTitleMap(List<EpubChapter>? chapters) {
    final out = <String, String>{};
    void visit(List<EpubChapter>? list) {
      if (list == null) {
        return;
      }
      for (final ch in list) {
        final href = ch.ContentFileName;
        final title = ch.Title?.trim();
        if (href != null && title != null && title.isNotEmpty) {
          out.putIfAbsent(_normalizeHref(href), () => title);
        }
        visit(ch.SubChapters);
      }
    }

    visit(chapters);
    return out;
  }

  static String _normalizeHref(String href) {
    final withoutAnchor = href.split('#').first;
    return Uri.decodeFull(withoutAnchor).replaceAll('\\', '/').trim();
  }

  static Uint8List? _extractCoverBytes(EpubBook book) {
    final images = book.Content?.Images;
    if (images == null || images.isEmpty) {
      return null;
    }

    final normImages = <String, List<int>>{};
    for (final entry in images.entries) {
      final content = entry.value.Content;
      if (content != null && content.isNotEmpty) {
        normImages[_normalizeHref(entry.key)] = content;
      }
    }
    if (normImages.isEmpty) {
      return null;
    }

    List<int>? findByHref(String rawHref) {
      final norm = _normalizeHref(rawHref);
      if (normImages.containsKey(norm)) return normImages[norm];
      final base = p.basename(norm);
      for (final e in normImages.entries) {
        if (e.key == base || e.key.endsWith('/$base')) {
          return e.value;
        }
      }
      return null;
    }

    final manifest =
        book.Schema?.Package?.Manifest?.Items ?? const <EpubManifestItem>[];

    // 1. EPUB 3 `properties="cover-image"` in `content.opf`
    for (final item in manifest) {
      final props = item.Properties?.toLowerCase() ?? '';
      if (props.contains('cover-image') && item.Href != null) {
        final found = findByHref(item.Href!);
        if (found != null) return Uint8List.fromList(found);
      }
    }

    // 2. EPUB 2 `<meta name="cover" content="<manifest-id>"/>` in `content.opf`
    final metaItems = book.Schema?.Package?.Metadata?.MetaItems;
    if (metaItems != null) {
      for (final meta in metaItems) {
        if (meta.Name?.toLowerCase() == 'cover' &&
            meta.Content != null &&
            meta.Content!.isNotEmpty) {
          final coverId = meta.Content!.trim();
          for (final item in manifest) {
            if (item.Id == coverId && item.Href != null) {
              final found = findByHref(item.Href!);
              if (found != null) return Uint8List.fromList(found);
            }
          }
        }
      }
    }

    // 3. Fallback: image path containing "cover"
    for (final entry in normImages.entries) {
      if (entry.key.toLowerCase().contains('cover')) {
        return Uint8List.fromList(entry.value);
      }
    }
    return null;
  }
}
