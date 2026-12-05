import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../settings/data/reading_prefs.dart';
import 'import_service.dart';

/// Scans v1 legacy directories (`Lingfer/ImportedBooks` and Documents) on first
/// launch of 2.0 and imports existing EPUB, TXT, and PDF books (`T5.3` rule 4).
class V1MigrationService {
  V1MigrationService({
    required ImportService importService,
    Future<List<Directory>> Function()? legacyDirsProvider,
  })  : _importService = importService,
        _legacyDirsProvider = legacyDirsProvider ?? _defaultLegacyDirs;

  final ImportService _importService;
  final Future<List<Directory>> Function() _legacyDirsProvider;

  static final RegExp _v1HashPrefixRegex = RegExp(r'^[0-9a-fA-F]{8}_(.+)$');
  static const Set<String> _supportedExts = <String>{'.epub', '.txt', '.pdf'};

  static Future<List<Directory>> _defaultLegacyDirs() async {
    final support = await getApplicationSupportDirectory();
    final docs = await getApplicationDocumentsDirectory();
    return <Directory>[
      Directory(p.join(support.path, 'Lingfer', 'ImportedBooks')),
      docs,
    ];
  }

  Future<int> migrateIfNeeded({
    required bool alreadyMigrated,
    required Future<void> Function() markMigrated,
  }) async {
    if (alreadyMigrated) {
      return 0;
    }

    var migratedCount = 0;
    final seenPaths = <String>{};
    final dirs = await _legacyDirsProvider();

    for (final dir in dirs) {
      if (!dir.existsSync()) {
        continue;
      }
      final entries = dir.listSync(followLinks: false).whereType<File>();
      for (final file in entries) {
        final canonical = file.absolute.path;
        if (!seenPaths.add(canonical)) {
          continue;
        }
        final ext = p.extension(file.path).toLowerCase();
        if (!_supportedExts.contains(ext)) {
          continue;
        }
        final rawBase = p.basenameWithoutExtension(file.path);
        final cleanTitle = _stripLegacyHashPrefix(rawBase);
        try {
          await _importService.importFromFile(
            file,
            overrideTitle: cleanTitle.isNotEmpty ? cleanTitle : null,
          );
          migratedCount++;
        } catch (_) {
          // Skip unreadable legacy files without blocking app launch.
        }
      }
    }

    await markMigrated();
    return migratedCount;
  }

  static String _stripLegacyHashPrefix(String baseName) {
    final match = _v1HashPrefixRegex.firstMatch(baseName);
    final stripped = match != null ? match.group(1)! : baseName;
    return stripped.replaceAll('_', ' ').trim();
  }
}

final v1MigrationServiceProvider = Provider<V1MigrationService>((ref) {
  return V1MigrationService(importService: ref.watch(importServiceProvider));
});

final v1MigrationBannerProvider = FutureProvider<int>((ref) async {
  final notifier = ref.read(readingPrefsProvider.notifier);
  if (notifier.isV1MigrationDone) {
    return 0;
  }
  return ref.read(v1MigrationServiceProvider).migrateIfNeeded(
        alreadyMigrated: notifier.isV1MigrationDone,
        markMigrated: notifier.markV1MigrationDone,
      );
});
