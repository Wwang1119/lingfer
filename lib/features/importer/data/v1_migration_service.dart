import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/db/books_dao.dart';
import '../../../core/db/providers.dart';
import '../../../core/db/reader_dao.dart';
import '../../../core/db/vocab_dao.dart';
import '../../learning_sync/domain/learning_scope.dart';
import '../../settings/data/reading_prefs.dart';
import 'import_service.dart';
import 'v1_migration_history.dart';
import 'v1_migration_models.dart';
import 'v1_sources.dart';
import 'v1_bookmarks.dart';
import 'v1_scan_and_asset_migrator.dart';
import 'v1_vocab_migrator.dart';

export 'v1_migration_models.dart';

/// Per-item idempotent, crash-safe, and SQLite-verified 1.2.9 -> 2.x migration
/// (`G1 · 保护已有书库`).
///
/// - Never deletes or modifies original 1.2.9 files;
/// - Records per-item verification in [V1MigrationLedger] so low-disk / crash /
///   force-quit interruptions retry only unfinished items without duplicates;
/// - Seals `markMigrated()` ONLY after every readable item passes SQLite checks;
/// - Preserves unsupported legacy files (e.g. `.docx`) with clear recovery path.
class V1MigrationService {
  V1MigrationService({
    required ImportService importService,
    BooksDao? booksDao,
    ReaderDao? readerDao,
    VocabDao? vocabDao,
    SharedPreferences? prefs,
    Future<List<Directory>> Function()? legacyDirsProvider,
    Future<Uint8List?> Function(String assetPath)? assetBytesLoader,
  }) : _importService = importService,
       _booksDao = booksDao,
       _readerDao = readerDao,
       _vocabDao = vocabDao,
       _prefs = prefs,
       _legacyDirsProvider = legacyDirsProvider ?? _defaultLegacyDirs,
       _assetBytesLoader = assetBytesLoader ?? _defaultAssetBytesLoader;

  final ImportService _importService;
  final BooksDao? _booksDao;
  final ReaderDao? _readerDao;
  final VocabDao? _vocabDao;
  final SharedPreferences? _prefs;
  final Future<List<Directory>> Function() _legacyDirsProvider;
  final Future<Uint8List?> Function(String assetPath) _assetBytesLoader;

  static Future<List<Directory>> _defaultLegacyDirs() async {
    final support = await getApplicationSupportDirectory();
    final docs = await getApplicationDocumentsDirectory();
    return <Directory>[
      Directory(p.join(support.path, 'Lingfer', 'ImportedBooks')),
      Directory(p.join(support.path, 'Lingfer', 'ScanBooks')),
      docs,
    ];
  }

  static Future<Uint8List?> _defaultAssetBytesLoader(String assetPath) async {
    try {
      final bd = await rootBundle.load(assetPath);
      return bd.buffer.asUint8List(bd.offsetInBytes, bd.lengthInBytes);
    } catch (_) {
      return null;
    }
  }

  Future<int> migrateIfNeeded({
    required bool alreadyMigrated,
    required Future<void> Function() markMigrated,
  }) async {
    final report = await runMigration(
      alreadyMigrated: alreadyMigrated,
      markMigrated: markMigrated,
    );
    return report.newlyMigratedBooks;
  }

  Future<V1MigrationReport>? _running;

  Future<V1MigrationReport> runMigration({
    required bool alreadyMigrated,
    required Future<void> Function() markMigrated,
  }) => _running ??=
      _runMigration(
        alreadyMigrated: alreadyMigrated,
        markMigrated: markMigrated,
      ).whenComplete(() {
        _running = null;
      });

  Future<V1MigrationReport> _runMigration({
    required bool alreadyMigrated,
    required Future<void> Function() markMigrated,
  }) async {
    final ledger = V1MigrationLedger.load(_prefs);
    final history = _booksDao == null
        ? null
        : await V1MigrationHistory.open(_booksDao.attachedDatabase);
    final restore = await history?.needsRecovery(ledger) ?? false;
    final stateMigrator =
        (_booksDao != null && _readerDao != null && _vocabDao != null)
        ? V1LegacyStateMigrator(
            booksDao: _booksDao,
            readerDao: _readerDao,
            vocabDao: _vocabDao,
          )
        : null;
    await backfillCompletedBookmarks(
      restoreRealKeys: stateMigrator == null
          ? null
          : (id, keys) => stateMigrator.restoreBookProgressAndMarks(
              bookId: id,
              prefs: _prefs,
              candidateStableKeys: keys,
            ),
      ledger: ledger,
      books: _booksDao,
      reader: _readerDao,
      prefs: _prefs,
    );
    if (alreadyMigrated && !restore && ledger.retryableFailures.isEmpty) {
      return V1MigrationReport(
        totalVerifiedBooks: ledger.succeededBooks.length,
        unsupportedPreserved: List<V1UnsupportedPreservedFile>.unmodifiable(
          ledger.unsupportedPreserved,
        ),
        preservedNoticeDismissed: ledger.preservedNoticeDismissed,
        isComplete: true,
      );
    }

    final dirs = await _legacyDirsProvider();
    final sources = await V1Sources.collect(_prefs, dirs, ledger, history);
    final ambiguousKeys = sources.ambiguousKeys;

    await ledger.save(_prefs);
    var newlyMigrated = 0;
    var migratedHighlights = 0;
    final scanAndAssetMigrator = V1ScanAndAssetMigrator(
      importService: _importService,
      isBookVerifiedInDb: _isBookVerifiedInDb,
      assetBytesLoader: _assetBytesLoader,
      stateMigrator: stateMigrator,
      ambiguousKeys: ambiguousKeys,
    );

    for (final entry in sources.candidates.entries) {
      final canonicalPath = entry.key;
      if (await history?.completed(canonicalPath, ledger) == true) continue;
      final file = entry.value;
      final lowerName = p.basename(canonicalPath).toLowerCase();
      final linkedShelf =
          sources.linked[canonicalPath] ?? const <V1LegacyShelfEntry>[];
      final primaryMeta = linkedShelf.isNotEmpty ? linkedShelf.first : null;

      if (lowerName.endsWith('.lingfer_scan.json')) {
        final res = await scanAndAssetMigrator.migrateScanManifest(
          canonicalKey: canonicalPath,
          manifestFile: file,
          meta: primaryMeta,
          linkedShelf: linkedShelf,
          ledger: ledger,
          prefs: _prefs,
          onUnsupportedWithoutText: (name, path) => V1Sources.recordUnsupported(
            ledger,
            fileName: name,
            preservedPath: path,
          ),
        );
        if (res.migratedNew) newlyMigrated++;
        migratedHighlights += res.restoredHighlights;
        await history?.recordBook(canonicalPath, ledger);
        await ledger.save(_prefs);
        continue;
      }

      final ext = p.extension(canonicalPath).toLowerCase();
      if (V1Sources.supportedExts.contains(ext)) {
        await _migrateSupportedBookFile(
          canonicalKey: canonicalPath,
          file: file,
          meta: primaryMeta,
          linkedShelf: linkedShelf,
          ledger: ledger,
          stateMigrator: stateMigrator,
          ambiguousKeys: ambiguousKeys,
          onNewBook: () => newlyMigrated++,
          onHighlightsRestored: (c) => migratedHighlights += c,
        );
        await history?.recordBook(canonicalPath, ledger);
        await ledger.save(_prefs);
      } else if (V1Sources.isUnsupportedExtension(ext) ||
          linkedShelf.isNotEmpty) {
        ledger.retryableFailures.remove(canonicalPath);
        V1Sources.recordUnsupported(
          ledger,
          fileName: V1Sources.stripLegacyHashPrefix(p.basename(canonicalPath)),
          preservedPath: canonicalPath,
        );
        await ledger.save(_prefs);
      }
    }

    for (final assetEntry in sources.assets) {
      final key = 'asset:${assetEntry.locator}';
      if (await history?.completed(key, ledger) == true) continue;
      final res = await scanAndAssetMigrator.migrateV1AssetBook(
        entry: assetEntry,
        ledger: ledger,
        prefs: _prefs,
      );
      if (res.migratedNew) newlyMigrated++;
      migratedHighlights += res.restoredHighlights;
      await history?.recordBook(key, ledger);
      await ledger.save(_prefs);
    }
    await ledger.save(_prefs);

    var migratedKnown = 0;
    var migratedVocab = 0;
    if (stateMigrator != null && !ledger.vocabMigrated) {
      try {
        final vocabRes = await stateMigrator.migrateKnownAndSavedVocab(_prefs);
        migratedKnown = vocabRes.knownCount;
        migratedVocab = vocabRes.vocabCount;
        ledger.retryableFailures.remove('legacy-vocabulary');
        // Failed book imports may contain the source of an as-yet unlinked word.
        ledger.vocabMigrated = ledger.retryableFailures.isEmpty;
      } catch (_) {
        ledger.retryableFailures['legacy-vocabulary'] =
            '旧版生词或复习记录尚未全部恢复，原始记录已保留。';
      }
      await ledger.save(_prefs);
    }

    final failures = ledger.retryableFailures.entries
        .map(
          (e) => V1RetryableFailure(
            key: e.key,
            displayName: V1Sources.stripLegacyHashPrefix(p.basename(e.key)),
            reason: e.value,
          ),
        )
        .toList(growable: false);

    final allVerified = failures.isEmpty;
    if (allVerified) {
      await history?.seal(ledger, _prefs);
      await markMigrated();
    }

    return V1MigrationReport(
      newlyMigratedBooks: newlyMigrated,
      totalVerifiedBooks: ledger.succeededBooks.length,
      migratedVocabCount: migratedVocab,
      migratedKnownCount: migratedKnown,
      migratedHighlightsCount: migratedHighlights,
      retryableFailures: failures,
      unsupportedPreserved: List<V1UnsupportedPreservedFile>.unmodifiable(
        ledger.unsupportedPreserved,
      ),
      preservedNoticeDismissed: ledger.preservedNoticeDismissed,
      isComplete: allVerified,
    );
  }

  Future<bool> _isBookVerifiedInDb(String bookId) async {
    if (_booksDao == null) return bookId.isNotEmpty;
    final book = await _booksDao.getBookById(bookId);
    if (book == null) return false;
    if (_readerDao == null) return true;
    final count = await _readerDao.countParagraphsForBook(bookId);
    return count > 0;
  }

  Future<void> _migrateSupportedBookFile({
    required String canonicalKey,
    required File file,
    required V1LegacyShelfEntry? meta,
    required List<V1LegacyShelfEntry> linkedShelf,
    required V1MigrationLedger ledger,
    required V1LegacyStateMigrator? stateMigrator,
    required Set<String> ambiguousKeys,
    required void Function() onNewBook,
    required void Function(int) onHighlightsRestored,
  }) async {
    final prevId = ledger.succeededBooks[canonicalKey];
    if (prevId != null && await _isBookVerifiedInDb(prevId)) {
      ledger.retryableFailures.remove(canonicalKey);
      return;
    }

    final rawBase = p.basenameWithoutExtension(file.path);
    final cleanTitle = meta?.title.isNotEmpty == true
        ? meta!.title
        : V1Sources.stripLegacyHashPrefix(rawBase);
    try {
      final bookId = await _importService.importFromFile(
        file,
        overrideTitle: cleanTitle.isNotEmpty ? cleanTitle : null,
        overrideAuthor: (meta != null && meta.author != '本地导入')
            ? meta.author
            : null,
      );
      if (!await _isBookVerifiedInDb(bookId)) {
        throw StateError(
          'SQLite verification failed for migrated book $bookId',
        );
      }
      if (stateMigrator != null) {
        final keys = V1ScanAndAssetMigrator.candidateStableKeys(
          cleanTitle,
          linkedShelf,
        );
        keys.removeWhere(ambiguousKeys.contains);
        final hl = await stateMigrator.restoreBookProgressAndMarks(
          prefs: _prefs,
          bookId: bookId,
          candidateStableKeys: keys,
        );
        onHighlightsRestored(hl);
      }
      ledger.succeededBooks[canonicalKey] = bookId;
      ledger.retryableFailures.remove(canonicalKey);
      onNewBook();
    } catch (err) {
      ledger.retryableFailures[canonicalKey] = '导入中断（${err.runtimeType}）';
    }
  }

  Future<void> dismissPreservedNotice() async {
    final ledger = V1MigrationLedger.load(_prefs);
    ledger.preservedNoticeDismissed = true;
    await ledger.save(_prefs);
  }
}

final v1MigrationServiceProvider = Provider<V1MigrationService>((ref) {
  return V1MigrationService(
    importService: ref.watch(importServiceProvider),
    booksDao: ref.watch(booksDaoProvider),
    readerDao: ref.watch(readerDaoProvider),
    vocabDao: ref.watch(vocabDaoProvider),
    prefs: ref.watch(sharedPreferencesProvider),
  );
});

final v1MigrationReportProvider = FutureProvider<V1MigrationReport>((
  ref,
) async {
  if (ref.watch(activeProfileProvider) != null) {
    return const V1MigrationReport();
  }
  final notifier = ref.read(readingPrefsProvider.notifier);
  return ref
      .read(v1MigrationServiceProvider)
      .runMigration(
        alreadyMigrated: notifier.isV1MigrationDone,
        markMigrated: notifier.markV1MigrationDone,
      );
});

final v1MigrationBannerProvider = FutureProvider<int>((ref) async {
  final report = await ref.watch(v1MigrationReportProvider.future);
  return report.newlyMigratedBooks;
});
