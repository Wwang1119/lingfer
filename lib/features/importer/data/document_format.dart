import 'dart:convert';
import 'dart:typed_data';

import 'epub_importer.dart';

/// Use the same type precedence as the two native inboxes. A ZIP is only
/// provisional until the EPUB package and metadata have been checked.
abstract final class DocumentFormat {
  static const maxInMemoryBytes = 150 * 1024 * 1024;
  static const headSize = 8192;

  /// Only infer UTF-16 from a BOM. A UTF-32 BOM or arbitrary binary NULs
  /// must not turn unknown data into a plain-text book.
  static Endian? utf16Order(Uint8List bytes) {
    if (bytes.length < 2) return null;
    if (bytes[0] == 0xfe && bytes[1] == 0xff) return Endian.big;
    if (bytes[0] == 0xff && bytes[1] == 0xfe) return Endian.little;
    return null;
  }

  static String? probe(Uint8List head, String fileName) {
    if (head.isEmpty) return null;
    if (head.length >= 4 &&
        head[0] == 0x50 &&
        head[1] == 0x4b &&
        head[2] == 3 &&
        head[3] == 4) {
      return '.epub';
    }
    final txt = fileName.toLowerCase().endsWith('.txt');
    final count = head.length < 1024 ? head.length : 1024;
    final prefix = latin1.decode(Uint8List.sublistView(head, 0, count));
    final marker = prefix.indexOf('%PDF-');
    if (marker >= 0 &&
        (!txt ||
            prefix
                .substring(0, marker)
                .replaceFirst('\xef\xbb\xbf', '')
                .trim()
                .isEmpty)) {
      return '.pdf';
    }
    if (!txt && fileName.isNotEmpty) return null;
    final length = head.length < headSize ? head.length : headSize;
    if (utf16Order(head) != null) {
      if (length < 4 || length.isOdd) return null;
      for (var i = 2; i < length; i += 2) {
        if (head[i] == 0 && head[i + 1] == 0) return null;
      }
    } else if (Uint8List.sublistView(head, 0, length).contains(0)) {
      return null;
    }
    return '.txt';
  }
}

/// Full validation for callers that already hold a complete candidate.
String? detectSupportedDocumentFormat(Uint8List bytes, {String fileName = ''}) {
  final ext = DocumentFormat.probe(bytes, fileName);
  if (ext == '.epub') {
    try {
      EpubImporter.validatePackage(bytes);
    } catch (_) {
      return null;
    }
  }
  return ext;
}
