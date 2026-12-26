import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';

import '../../../core/storage/book_storage_paths.dart';
import '../domain/parsed_document.dart';
import 'import_service.dart';
import 'txt_importer.dart';
import 'v1_migration_models.dart';
import 'v1_vocab_migrator.dart';

// Older builds included editions that have since been retired. Reconnect
// bookmarks only if the reader has independently imported the identical file.
// Keep the legacy preferences untouched. Never substitute another edition.
const _retiredDigests = <String, String>{
  'assets/books/cha_guan.epub':
      'ce415f3a32ec649d80194011c29a2e5bc062ecf5669ed8624dea05df12a16dcf',
  'assets/books/wo_zhe_yi_bei_zi.epub':
      '012d8bcf28d82dda9a711f8837bfa7b3526493b47daabb0d3fca4566e53c5c87',
  'assets/books/sample_paper.pdf':
      '179d593e377b92a1b0274d0f54233730ffc8a72e86cd967f622e6d8584390e2d',
  'assets/books/the_small_repair.pdf':
      'b37ef01647198fce6d1303c403f574e6e5221b57baae557248b8514084a09380',
};

/// Helper migrating 1.2.9 ScanBook manifests (`*.lingfer_scan.json`) and
/// 1.2.9 bundled asset shelf entries (`G1.1` & `G1.2`).
class V1ScanAndAssetMigrator {
  const V1ScanAndAssetMigrator({
    required this.importService,
    required this.isBookVerifiedInDb,
    required this.assetBytesLoader,
    this.stateMigrator,
    this.ambiguousKeys = const {},
  });

  final ImportService importService;
  final Future<bool> Function(String bookId) isBookVerifiedInDb;
  final Future<Uint8List?> Function(String assetPath) assetBytesLoader;
  final V1LegacyStateMigrator? stateMigrator;
  final Set<String> ambiguousKeys;

  static const Uuid _uuid = Uuid();

  static List<String> candidateStableKeys(
    String cleanTitle,
    List<V1LegacyShelfEntry> linkedShelf,
  ) {
    final keys = <String>{for (final e in linkedShelf) ...e.stableKeys};
    if (keys.isEmpty) keys.addAll(legacyKeysForTitle(cleanTitle));
    return keys.toList();
  }

  Future<({bool migratedNew, int restoredHighlights})> migrateScanManifest({
    required String canonicalKey,
    required File manifestFile,
    required V1LegacyShelfEntry? meta,
    required List<V1LegacyShelfEntry> linkedShelf,
    required V1MigrationLedger ledger,
    required SharedPreferences? prefs,
    required void Function(String fileName, String preservedPath)
    onUnsupportedWithoutText,
  }) async {
    final prevId = ledger.succeededBooks[canonicalKey];
    if (prevId != null && await isBookVerifiedInDb(prevId)) {
      ledger.retryableFailures.remove(canonicalKey);
      return (migratedNew: false, restoredHighlights: 0);
    }

    try {
      final manifest = await manifestFile.readAsBytes();
      final decoded = jsonDecode(utf8.decode(manifest));
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Invalid 1.2.9 scan manifest');
      }
      final title = meta?.title.isNotEmpty == true
          ? meta!.title
          : (decoded['title'] as String? ?? '扫描文稿').trim();
      final pagesRaw = decoded['pages'];
      if (pagesRaw is! List || pagesRaw.isEmpty) {
        throw const FormatException('Empty 1.2.9 scan pages');
      }

      final chapters = <ParsedChapter>[];
      for (var i = 0; i < pagesRaw.length; i++) {
        final page = pagesRaw[i];
        if (page is! Map) continue;
        final text = _extractScanPageText(page);
        if (text.isEmpty) continue;
        final parsed = TxtImporter.parseString(
          text,
          fallbackTitle: 'Page ${i + 1}',
          recognizeHeadings: false,
        );
        final paras = parsed.chapters.expand((c) => c.paragraphs).toList();
        if (paras.isNotEmpty) {
          chapters.add(
            ParsedChapter(title: 'Page ${i + 1}', paragraphs: paras),
          );
        }
      }

      if (chapters.isEmpty) {
        onUnsupportedWithoutText(title, canonicalKey);
        ledger.retryableFailures.remove(canonicalKey);
        return (migratedNew: false, restoredHighlights: 0);
      }

      if (chapters.length < pagesRaw.length) {
        onUnsupportedWithoutText(title, canonicalKey);
      }
      final proposedId = _uuid.v4();
      final bookId = await importService.persistParsedDocument(
        bookId: proposedId,
        contentHash: 'scan:${sha256.convert(manifest)}',
        parsed: ParsedDocument(
          title: title,
          author: chapters.length == pagesRaw.length
              ? '${chapters.length} 页扫描'
              : '已识别 ${chapters.length} / ${pagesRaw.length} 页',
          chapters: chapters,
        ),
        sourceType: 'scan',
        filePath: '${BookStoragePaths.scanLogicalScheme}$proposedId',
      );
      if (!await isBookVerifiedInDb(bookId)) {
        throw StateError('SQLite verification failed for scan book $bookId');
      }

      var hl = 0;
      if (stateMigrator != null) {
        hl = await stateMigrator!.restoreBookProgressAndMarks(
          prefs: prefs,
          bookId: bookId,
          candidateStableKeys: candidateStableKeys(title, linkedShelf)
            ..removeWhere(ambiguousKeys.contains),
        );
      }
      ledger.succeededBooks[canonicalKey] = bookId;
      ledger.retryableFailures.remove(canonicalKey);
      return (migratedNew: true, restoredHighlights: hl);
    } catch (err) {
      ledger.retryableFailures[canonicalKey] = '扫描册暂时无法读取（${err.runtimeType}）';
      return (migratedNew: false, restoredHighlights: 0);
    }
  }

  Future<({bool migratedNew, int restoredHighlights})> migrateV1AssetBook({
    required V1LegacyShelfEntry entry,
    required V1MigrationLedger ledger,
    required SharedPreferences? prefs,
  }) async {
    final key = 'asset:${entry.locator}';
    final prevId = ledger.succeededBooks[key];
    if (prevId != null && await isBookVerifiedInDb(prevId)) {
      ledger.retryableFailures.remove(key);
      return (migratedNew: false, restoredHighlights: 0);
    }

    final gift = entry.locator == 'assets/books/gift_of_the_magi.txt';
    final mappedAsset = gift
        ? 'assets/books/gift_of_the_magi.epub'
        : entry.locator;
    try {
      final retired = _retiredDigests[entry.locator];
      final String bookId;
      if (retired != null) {
        final original = await stateMigrator?.booksDao.getBookByContentHash(
          retired,
        );
        if (original == null) {
          ledger.retryableFailures[key] =
              '《${entry.title}》的旧版内置文件已不随包提供。阅读记录仍在本机，导入相同版本的原文件后可重试。';
          return (migratedNew: false, restoredHighlights: 0);
        }
        bookId = original.id;
      } else {
        if (!RegExp(
          r'^assets/books/[^/\\]+\.(txt|epub)$',
          caseSensitive: false,
        ).hasMatch(mappedAsset)) {
          throw StateError('Unsupported legacy asset');
        }
        final bytes = await assetBytesLoader(mappedAsset);
        if (bytes == null || bytes.isEmpty) {
          throw StateError('Missing legacy asset');
        }
        final title = gift ? 'The Gift of the Magi' : entry.title;
        final author = gift && entry.author == '公版书'
            ? 'O. Henry'
            : entry.author;
        bookId = mappedAsset.toLowerCase().endsWith('.txt')
            ? await importService.importTextBytes(
                bytes: bytes,
                title: title,
                author: author,
              )
            : await importService.importEpubBytes(
                bytes: bytes,
                overrideTitle: title,
                overrideAuthor: author,
              );
      }
      if (!await isBookVerifiedInDb(bookId)) {
        throw StateError('Missing content for legacy asset');
      }
      var hl = 0;
      if (stateMigrator != null) {
        hl = await stateMigrator!.restoreBookProgressAndMarks(
          prefs: prefs,
          bookId: bookId,
          candidateStableKeys: <String>[entry.stableKey],
        );
      }
      ledger.succeededBooks[key] = bookId;
      ledger.retryableFailures.remove(key);
      return (migratedNew: true, restoredHighlights: hl);
    } catch (err) {
      ledger.retryableFailures[key] = '旧版书目尚未恢复（${err.runtimeType}）';
      return (migratedNew: false, restoredHighlights: 0);
    }
  }

  static String _extractScanPageText(Map<dynamic, dynamic> page) {
    final cache = page['cache'];
    if (cache is! Map) return '';
    final cleaned = (cache['cleanedText'] as String? ?? '').trim();
    if (cleaned.isNotEmpty) return cleaned;
    final raw = (cache['rawText'] as String? ?? '').trim();
    if (raw.isNotEmpty) return raw;
    final lines = cache['lines'];
    if (lines is List) {
      return lines
          .whereType<Map>()
          .map((l) => (l['text'] as String? ?? '').trim())
          .where((s) => s.isNotEmpty)
          .join('\n');
    }
    return '';
  }
}
