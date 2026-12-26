import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/storage/preference_write.dart';

const String kV1MigrationLedgerPrefsKey = 'lingfer.v2.v1_migration_ledger_json';

/// Represents a legacy 1.2.9 file whose format is not directly opened by 2.x
/// (such as `.docx`), preserved intact at its original on-device path (`G1.2`).
@immutable
class V1UnsupportedPreservedFile {
  const V1UnsupportedPreservedFile({
    required this.fileName,
    required this.preservedPath,
    required this.extension,
  });

  factory V1UnsupportedPreservedFile.fromJson(Map<String, dynamic> json) {
    return V1UnsupportedPreservedFile(
      fileName: (json['fileName'] as String? ?? '').trim(),
      preservedPath: (json['preservedPath'] as String? ?? '').trim(),
      extension: (json['extension'] as String? ?? '').trim(),
    );
  }

  final String fileName;
  final String preservedPath;
  final String extension;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'fileName': fileName,
    'preservedPath': preservedPath,
    'extension': extension,
  };
}

@immutable
class V1RetryableFailure {
  const V1RetryableFailure({
    required this.key,
    required this.displayName,
    required this.reason,
  });

  final String key;
  final String displayName;
  final String reason;
}

/// Persistent per-item migration ledger (`G1.2` & `G1.3`):
/// Tracks verified per-book imports, retryable failures, and preserved
/// unsupported files so interrupted or low-disk runs never duplicate books
/// and never silently seal migration before every readable item is verified.
class V1MigrationLedger {
  V1MigrationLedger({
    Map<String, String>? succeededBooks,
    Map<String, String>? retryableFailures,
    List<V1UnsupportedPreservedFile>? unsupportedPreserved,
    this.completionToken,
    this.vocabMigrated = false,
    this.preservedNoticeDismissed = false,
  }) : succeededBooks = succeededBooks ?? <String, String>{},
       retryableFailures = retryableFailures ?? <String, String>{},
       unsupportedPreserved =
           unsupportedPreserved ?? <V1UnsupportedPreservedFile>[];

  factory V1MigrationLedger.load(SharedPreferences? prefs) {
    final raw = prefs?.get(kV1MigrationLedgerPrefsKey);
    if (raw == null || raw == '') return V1MigrationLedger();
    if (raw is! String) throw const FormatException('Invalid migration ledger');
    try {
      final map = jsonDecode(raw);
      if (map is! Map<String, dynamic>) {
        throw const FormatException('Invalid migration ledger');
      }
      final succ = <String, String>{};
      final rawSucc = map['succeededBooks'];
      if (rawSucc is Map) {
        rawSucc.forEach((k, v) {
          if (k is String && v is String && v.isNotEmpty) succ[k] = v;
        });
      }
      final fail = <String, String>{};
      final rawFail = map['retryableFailures'];
      if (rawFail is Map) {
        rawFail.forEach((k, v) {
          if (k is String && v is String) fail[k] = v;
        });
      }
      final unsup = <V1UnsupportedPreservedFile>[];
      final rawUnsup = map['unsupportedPreserved'];
      if (rawUnsup is List) {
        for (final item in rawUnsup) {
          if (item is Map<String, dynamic>) {
            final parsed = V1UnsupportedPreservedFile.fromJson(item);
            if (parsed.fileName.isNotEmpty) unsup.add(parsed);
          }
        }
      }
      return V1MigrationLedger(
        completionToken: map['completionToken'] as String?,
        succeededBooks: succ,
        retryableFailures: fail,
        unsupportedPreserved: unsup,
        vocabMigrated: map['vocabMigrated'] == true,
        preservedNoticeDismissed: map['preservedNoticeDismissed'] == true,
      );
    } catch (_) {
      // Do not overwrite an unreadable record or claim a completed upgrade.
      throw const FormatException('Invalid migration ledger');
    }
  }

  final Map<String, String> succeededBooks;
  final Map<String, String> retryableFailures;
  final List<V1UnsupportedPreservedFile> unsupportedPreserved;
  String? completionToken;
  bool vocabMigrated;
  bool preservedNoticeDismissed;

  Future<void> save(SharedPreferences? prefs) async {
    if (prefs == null) return;
    final payload = <String, dynamic>{
      if (completionToken != null) 'completionToken': completionToken,
      'succeededBooks': succeededBooks,
      'retryableFailures': retryableFailures,
      'unsupportedPreserved': unsupportedPreserved
          .map((e) => e.toJson())
          .toList(growable: false),
      'vocabMigrated': vocabMigrated,
      'preservedNoticeDismissed': preservedNoticeDismissed,
    };
    await writePreferenceChecked(
      prefs,
      () => prefs.setString(kV1MigrationLedgerPrefsKey, jsonEncode(payload)),
    );
  }
}

@immutable
class V1MigrationReport {
  const V1MigrationReport({
    this.newlyMigratedBooks = 0,
    this.totalVerifiedBooks = 0,
    this.migratedVocabCount = 0,
    this.migratedKnownCount = 0,
    this.migratedHighlightsCount = 0,
    this.retryableFailures = const <V1RetryableFailure>[],
    this.unsupportedPreserved = const <V1UnsupportedPreservedFile>[],
    this.preservedNoticeDismissed = false,
    this.isComplete = true,
  });

  final int newlyMigratedBooks;
  final int totalVerifiedBooks;
  final int migratedVocabCount;
  final int migratedKnownCount;
  final int migratedHighlightsCount;
  final List<V1RetryableFailure> retryableFailures;
  final List<V1UnsupportedPreservedFile> unsupportedPreserved;
  final bool preservedNoticeDismissed;
  final bool isComplete;

  bool get hasRetryableFailures => retryableFailures.isNotEmpty;
  bool get showUnsupportedNotice =>
      unsupportedPreserved.isNotEmpty && !preservedNoticeDismissed;
}

/// Parsed 1.2.9 `lens_shelf_v2` book entry.
@immutable
class V1LegacyShelfEntry {
  const V1LegacyShelfEntry({
    required this.title,
    required this.author,
    required this.levelName,
    required this.levelLabel,
    required this.source,
    required this.locator,
    this.coverFilePath,
  });

  final String title;
  final String author;
  final String levelName;
  final String levelLabel;
  final String source;
  final String locator;
  final String? coverFilePath;

  String get stableKey {
    final normTitle = title.trim().replaceAll(RegExp(r'\s+'), ' ');
    final normLevel = levelLabel.trim().replaceAll(RegExp(r'\s+'), ' ');
    return '${normTitle}_$normLevel';
  }

  // The shipped enum labels are part of the persisted key. Also accept
  // abbreviated labels produced by earlier migration builds and fixtures.
  Iterable<String> get stableKeys sync* {
    yield stableKey;
    final alternate = _shortLabels[levelName];
    if (alternate != null && alternate != levelLabel) {
      final norm = title.trim().replaceAll(RegExp(r'\s+'), ' ');
      yield '${norm}_$alternate';
    }
  }
}

const _v1LevelLabels = {
  'zhongkao': '中考词汇',
  'gaokao': '高考词汇',
  'cet4': '四级考点',
  'cet6': '六级考点',
  'kaoyan': '考研英语',
  'ielts': '雅思核心',
  'toefl': '托福高频',
  'middleSchool': '初中',
  'highSchool': '高中',
  'postgraduate': '考研',
  'gre': 'GRE',
};

const Map<String, String> _shortLabels = <String, String>{
  'middleSchool': '初中',
  'highSchool': '高中',
  'cet4': '四级',
  'cet6': '六级',
  'kaoyan': '考研',
  'postgraduate': '考研',
  'ielts': '雅思',
  'toefl': '托福',
  'gre': 'GRE',
};

Iterable<String> legacyKeysForTitle(String title) sync* {
  final norm = title.trim().replaceAll(RegExp(r'\s+'), ' ');
  for (final label in {..._v1LevelLabels.values, ..._shortLabels.values}) {
    yield '${norm}_$label';
  }
}

List<V1LegacyShelfEntry> parseV1ShelfEntries(
  SharedPreferences? prefs, {
  void Function()? onInvalid,
}) {
  final raw = prefs?.get('lens_shelf_v2');
  if (raw == null || raw == '') return const <V1LegacyShelfEntry>[];
  try {
    final decoded = jsonDecode(raw as String);
    if (decoded is! List) throw const FormatException('Invalid shelf');
    final out = <V1LegacyShelfEntry>[];
    for (final item in decoded) {
      if (item is! Map) {
        onInvalid?.call();
        continue;
      }
      try {
        final title = (item['title'] as String? ?? '').trim();
        final author = (item['author'] as String? ?? '').trim();
        final level =
            ((item['level'] ?? item['defaultLevel']) as String? ?? 'cet4')
                .trim();
        final source = (item['source'] as String? ?? '').trim();
        final locator = (item['locator'] as String? ?? '').trim();
        if (source == 'mock') continue;
        if (title.isEmpty || locator.isEmpty) {
          onInvalid?.call();
          continue;
        }
        out.add(
          V1LegacyShelfEntry(
            title: title,
            author: author.isEmpty ? '本地导入' : author,
            levelName: level,
            levelLabel: _v1LevelLabels[level] ?? level,
            source: source,
            locator: locator,
            coverFilePath: item['coverFilePath'] as String?,
          ),
        );
      } catch (_) {
        onInvalid?.call();
      }
    }
    return out;
  } catch (_) {
    onInvalid?.call();
    return const <V1LegacyShelfEntry>[];
  }
}

/// Resolves 1.2.9 absolute paths across iOS app-update sandbox container UUID
/// relocations by matching `/Lingfer/ImportedBooks/<rel>` or `/Lingfer/ScanBooks/<rel>`.
File? resolveV1RelocatedFile(String locator, List<Directory> searchDirs) {
  final normalized = locator.replaceAll(r'\', '/');
  if (normalized.isEmpty || normalized.split('/').contains('..')) return null;

  bool regular(File file, [Directory? root]) {
    try {
      if (FileSystemEntity.typeSync(file.path, followLinks: false) !=
          FileSystemEntityType.file) {
        return false;
      }
      if (root == null) return true;
      if (FileSystemEntity.isLinkSync(root.path)) return false;
      final relative = p.relative(file.path, from: root.path);
      return p.equals(
        file.resolveSymbolicLinksSync(),
        p.join(root.resolveSymbolicLinksSync(), relative),
      );
    } on FileSystemException {
      return false;
    }
  }

  // Old ingestion could legitimately retain the exact user-selected file
  // when a copy failed. Never follow a symlink out of an old library.
  final direct = File(locator);
  final roots = searchDirs.where(
    (dir) => p.isWithin(dir.absolute.path, direct.absolute.path),
  );
  if (regular(direct, roots.firstOrNull)) return direct;
  for (final marker in const <String>[
    '/Lingfer/ImportedBooks/',
    '/Lingfer/ScanBooks/',
    '/Documents/',
  ]) {
    final idx = normalized.lastIndexOf(marker);
    if (idx < 0) continue;
    final rel = normalized.substring(idx + marker.length);
    if (rel.isEmpty ||
        p.posix.isAbsolute(rel) ||
        rel.split('/').contains('..')) {
      return null;
    }
    final exact = <String, File>{};
    final possible = <String, File>{};
    for (final dir in searchDirs) {
      final candidate = File(p.join(dir.path, rel));
      if (regular(candidate, dir)) {
        final normalized = p.normalize(dir.path).replaceAll(r'\', '/');
        final matches = normalized.endsWith(
          marker.substring(0, marker.length - 1),
        );
        (matches ? exact : possible)[candidate.absolute.path] = candidate;
      }
      final byName = File(p.join(dir.path, p.basename(rel)));
      if (regular(byName, dir)) possible[byName.absolute.path] = byName;
    }
    if (exact.length == 1) return exact.values.single;
    if (possible.length == 1) return possible.values.single;
    return null;
  }
  return null;
}
