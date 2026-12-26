import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'legacy_scan_manifest.dart';
import 'v1_migration_history.dart';
import 'v1_migration_models.dart';

/// Collect source files without blocking reads of the usable parts of the
/// library. Keep duplicate stable titles from sharing progress or bookmarks.
class V1Sources {
  const V1Sources(
    this.candidates,
    this.linked,
    this.assets,
    this._owners,
    this._inferred,
  );

  final Map<String, File> candidates;
  final Map<String, List<V1LegacyShelfEntry>> linked;
  final List<V1LegacyShelfEntry> assets;
  final Map<String, Set<String>> _owners;
  final Map<String, String?> _inferred;

  static String _title(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), ' ');

  /// A locator explicitly listed by 1.2.9 owns its keys even when its file
  /// is temporarily missing. A filename can only supply an unclaimed key.
  List<String> keysFor(
    String path,
    String title,
    List<V1LegacyShelfEntry> entries,
  ) {
    if (entries.isNotEmpty) {
      return {
        for (final entry in entries)
          for (final key in entry.stableKeys)
            if (_owners[key]?.length == 1 &&
                _owners[key]!.contains(entry.locator))
              key,
      }.toList();
    }
    if (title.isEmpty || _inferred[_title(title)] != path) return const [];
    return legacyKeysForTitle(title).toList();
  }

  /// Resolve title collisions before restoring anything, independent of the
  /// order returned by Directory.list. This also covers previously imported
  /// and subsequently removed books when retrying a partially failed upgrade.
  static Future<Map<String, String?>> _inferTitles(
    Map<String, File> files,
    Map<String, List<V1LegacyShelfEntry>> linked,
    List<V1LegacyShelfEntry> shelf,
  ) async {
    // A reader may have changed their exam level since saving their place.
    final paths = <String, String?>{
      for (final item in shelf) _title(item.title): null,
    };
    for (final entry in files.entries) {
      final path = entry.key;
      if (linked.containsKey(path)) continue;
      final String title;
      if (supportedExts.contains(p.extension(path).toLowerCase())) {
        title = stripLegacyHashPrefix(p.basenameWithoutExtension(path));
      } else if (path.toLowerCase().endsWith('.lingfer_scan.json')) {
        try {
          title = (await LegacyScanManifest.load(entry.value)).title;
        } catch (_) {
          // A broken manifest could own any key. The normal importer will
          // still report it and preserve a retry, and linked books still work.
          return const {};
        }
      } else {
        continue;
      }
      if (title.isEmpty) continue;
      paths.update(_title(title), (_) => null, ifAbsent: () => path);
    }
    return paths;
  }

  static final RegExp _v1HashPrefixRegex = RegExp(r'^[0-9a-fA-F]{8}_(.+)$');
  static const Set<String> supportedExts = <String>{'.epub', '.txt', '.pdf'};
  static const Set<String> _knownUnsupportedDocExts = <String>{
    '.docx',
    '.doc',
    '.rtf',
    '.mobi',
    '.azw3',
    '.pptx',
    '.xlsx',
  };

  static bool isUnsupportedExtension(String ext) {
    return _knownUnsupportedDocExts.contains(ext.toLowerCase());
  }

  static void recordUnsupported(
    V1MigrationLedger ledger, {
    required String fileName,
    required String preservedPath,
  }) {
    if (ledger.unsupportedPreserved.any(
      (e) => e.preservedPath == preservedPath,
    )) {
      return;
    }
    ledger.unsupportedPreserved.add(
      V1UnsupportedPreservedFile(
        fileName: fileName,
        preservedPath: preservedPath,
        extension: p.extension(preservedPath).toLowerCase(),
      ),
    );
  }

  static String stripLegacyHashPrefix(String baseName) {
    final match = _v1HashPrefixRegex.firstMatch(baseName);
    final stripped = match != null ? match.group(1)! : baseName;
    return stripped.replaceAll('_', ' ').trim();
  }

  static Future<V1Sources> collect(
    SharedPreferences? prefs,
    List<Directory> dirs,
    V1MigrationLedger ledger,
    V1MigrationHistory? history,
  ) async {
    const shelfProblem = 'legacy-shelf';
    ledger.retryableFailures.remove(shelfProblem);
    final shelfEntries = parseV1ShelfEntries(
      prefs,
      onInvalid: () {
        ledger.retryableFailures[shelfProblem] =
            '旧书架中有无法读取的条目。其余书籍仍可使用，原记录已保留。';
      },
    );
    final owners = <String, Set<String>>{};
    for (final entry in shelfEntries) {
      for (final key in entry.stableKeys) {
        (owners[key] ??= {}).add(entry.locator);
      }
    }
    final shelfByPath = <String, List<V1LegacyShelfEntry>>{};
    final assetEntries = <V1LegacyShelfEntry>[];

    for (final entry in shelfEntries) {
      if (entry.source == 'asset') {
        assetEntries.add(entry);
        continue;
      }
      final resolved = resolveV1RelocatedFile(entry.locator, dirs);
      if (resolved != null) {
        ledger.retryableFailures.remove(entry.locator);
        shelfByPath
            .putIfAbsent(resolved.absolute.path, () => <V1LegacyShelfEntry>[])
            .add(entry);
      } else if (await history?.completed(entry.locator, ledger) != true &&
          !ledger.succeededBooks.containsKey(entry.locator)) {
        ledger.retryableFailures[entry.locator] = '没有找到旧版原文件，请检查原文件是否仍在本机';
      }
    }

    final candidateFiles = <String, File>{
      for (final path in shelfByPath.keys) path: File(path),
    };
    for (final dir in dirs) {
      final key = 'legacy-folder:${p.basename(dir.path)}';
      try {
        ledger.retryableFailures.remove(key);
        if (!await dir.exists()) continue;
        if (await FileSystemEntity.isLink(dir.path)) {
          ledger.retryableFailures[key] = '旧书目录指向了其他位置，请检查原文件。';
          continue;
        }
        await for (final entity in dir.list(followLinks: false)) {
          if (entity is File) {
            candidateFiles.putIfAbsent(entity.absolute.path, () => entity);
          }
        }
      } on FileSystemException {
        ledger.retryableFailures[key] = '暂时无法读取旧书目录，可稍后重试。';
      }
    }

    _moveLedgerKeys(candidateFiles, ledger);
    final needsInference =
        candidateFiles.length > shelfByPath.length &&
        !ledger.retryableFailures.keys.any(
          (key) => key == shelfProblem || key.startsWith('legacy-folder:'),
        ) &&
        (prefs?.getKeys().any(
              (key) =>
                  key.startsWith('bookmark') ||
                  key.startsWith('progress_') ||
                  key.startsWith('highlights_'),
            ) ??
            false);
    return V1Sources(
      candidateFiles,
      shelfByPath,
      assetEntries,
      owners,
      needsInference
          ? await _inferTitles(candidateFiles, shelfByPath, shelfEntries)
          : const {},
    );
  }

  /// Only reconcile a missing path with the unique matching relative path in
  /// the same legacy directory. A namesake in another folder is unrelated.
  static void _moveLedgerKeys(
    Map<String, File> current,
    V1MigrationLedger ledger,
  ) {
    final targets = <String, Set<String>>{};
    for (final path in current.keys) {
      (targets[V1MigrationHistory.source(path)] ??= {}).add(path);
    }
    String? replacement(String oldPath) {
      if (current.containsKey(oldPath) || !p.isAbsolute(oldPath)) return null;
      final paths = targets[V1MigrationHistory.source(oldPath)];
      if (paths == null || paths.length != 1 || File(oldPath).existsSync()) {
        return null;
      }
      return paths.single;
    }

    for (final path in ledger.retryableFailures.keys.toList()) {
      if (replacement(path) != null) ledger.retryableFailures.remove(path);
    }
    for (final path in ledger.succeededBooks.keys.toList()) {
      final next = replacement(path);
      if (next == null) continue;
      final previous = ledger.succeededBooks.remove(path)!;
      ledger.succeededBooks.putIfAbsent(next, () => previous);
    }
    for (var i = 0; i < ledger.unsupportedPreserved.length; i++) {
      final previous = ledger.unsupportedPreserved[i];
      final next = replacement(previous.preservedPath);
      if (next != null) {
        ledger.unsupportedPreserved[i] = V1UnsupportedPreservedFile(
          fileName: previous.fileName,
          preservedPath: next,
          extension: previous.extension,
        );
      }
    }
  }
}
