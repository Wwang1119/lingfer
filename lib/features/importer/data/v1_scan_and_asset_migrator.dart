import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../../core/storage/book_storage_paths.dart';
import '../domain/parsed_document.dart';
import 'import_service.dart';
import 'txt_importer.dart';
import 'v1_migration_models.dart';
import 'v1_vocab_migrator.dart';

/// Helper migrating 1.2.9 ScanBook manifests (`*.lingfer_scan.json`) and
/// 1.2.9 bundled asset shelf entries (`G1.1` & `G1.2`).
class V1ScanAndAssetMigrator {
  const V1ScanAndAssetMigrator({
    required this.importService,
    required this.isBookVerifiedInDb,
    required this.assetBytesLoader,
    this.stateMigrator,
  });

  final ImportService importService;
  final Future<bool> Function(String bookId) isBookVerifiedInDb;
  final Future<Uint8List?> Function(String assetPath) assetBytesLoader;
  final V1LegacyStateMigrator? stateMigrator;

  static const Uuid _uuid = Uuid();

  static List<String> candidateStableKeys(
    String cleanTitle,
    List<V1LegacyShelfEntry> linkedShelf,
  ) {
    final keys = <String>{for (final e in linkedShelf) e.stableKey};
    if (keys.isNotEmpty) return keys.toList(growable: false);
    final norm = cleanTitle.trim().replaceAll(RegExp(r'\s+'), ' ');
    for (final lbl in const <String>[
      '初中',
      '高中',
      '四级',
      '六级',
      '考研',
      '雅思',
      '托福',
      'GRE',
    ]) {
      keys.add('${norm}_$lbl');
    }
    return keys.toList(growable: false);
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
      final decoded = jsonDecode(await manifestFile.readAsString());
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
        return (migratedNew: false, restoredHighlights: 0);
      }

      final bookId = _uuid.v4();
      await importService.persistParsedDocument(
        bookId: bookId,
        parsed: ParsedDocument(
          title: title,
          author: '${chapters.length} 页扫描',
          chapters: chapters,
        ),
        sourceType: 'scan',
        filePath: '${BookStoragePaths.scanLogicalScheme}$bookId',
      );
      if (!await isBookVerifiedInDb(bookId)) {
        throw StateError('SQLite verification failed for scan book $bookId');
      }

      var hl = 0;
      if (stateMigrator != null) {
        hl = await stateMigrator!.restoreBookProgressAndMarks(
          prefs: prefs,
          bookId: bookId,
          candidateStableKeys: candidateStableKeys(title, linkedShelf),
        );
      }
      ledger.succeededBooks[canonicalKey] = bookId;
      ledger.retryableFailures.remove(canonicalKey);
      return (migratedNew: true, restoredHighlights: hl);
    } catch (err) {
      ledger.retryableFailures[canonicalKey] = err.toString();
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
      return (migratedNew: false, restoredHighlights: 0);
    }

    final mappedAsset = entry.locator.contains('gift_of_the_magi')
        ? 'assets/books/gift_of_the_magi.epub'
        : entry.locator;
    try {
      final bytes = await assetBytesLoader(mappedAsset);
      if (bytes == null || bytes.isEmpty) {
        throw StateError('Missing legacy asset');
      }
      final bookId = await importService.importEpubBytes(
        bytes: bytes,
        overrideTitle: entry.locator.contains('gift_of_the_magi')
            ? 'The Gift of the Magi & Other Stories'
            : entry.title,
        overrideAuthor: entry.author == '公版书' ? 'O. Henry' : entry.author,
      );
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
