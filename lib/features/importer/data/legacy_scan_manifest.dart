import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';

/// The original scan contains coordinates, cached text, and private paths.
/// Neither the manifest nor the path list belongs in a user-facing export.
class LegacyScanManifest {
  const LegacyScanManifest(this.title, this.digest, this.pages);

  final String title;
  final String digest;
  final List<({String? path, String text})> pages;

  static Future<LegacyScanManifest> load(File file) =>
      Isolate.run(() => read(file));

  /// Use only from a worker isolate. Reject a truncated, growing, or
  /// oversized manifest without marking its migration as complete.
  static LegacyScanManifest read(File file) {
    final handle = file.openSync();
    try {
      final size = handle.lengthSync();
      if (size <= 0 || size > 32 * 1024 * 1024) {
        throw const FormatException('Scan manifest size');
      }
      final bytes = handle.readSync(size);
      if (bytes.length != size || handle.lengthSync() != size) {
        throw const FormatException('Scan manifest changed');
      }
      final data = jsonDecode(utf8.decode(bytes));
      if (data is! Map || data['pages'] is! List) {
        throw const FormatException('Invalid scan manifest');
      }
      final pages = data['pages'] as List;
      if (pages.isEmpty) throw const FormatException('Empty scan');
      return LegacyScanManifest(
        _string(data['title']),
        sha256.convert(bytes).toString(),
        [
          for (final page in pages)
            (
              path: page is Map && page['path'] is String
                  ? page['path'] as String
                  : null,
              text: page is Map ? _text(page['cache']) : '',
            ),
        ],
      );
    } finally {
      handle.closeSync();
    }
  }

  static String _string(Object? value) => value is String ? value.trim() : '';

  static String _text(Object? cache) {
    if (cache is! Map) return '';
    for (final key in ['cleanedText', 'rawText']) {
      final text = _string(cache[key]);
      if (text.isNotEmpty) return text;
    }
    final lines = cache['lines'];
    if (lines is! List) return '';
    return lines
        .whereType<Map>()
        .map((l) => _string(l['text']))
        .where((s) => s.isNotEmpty)
        .join('\n');
  }
}
