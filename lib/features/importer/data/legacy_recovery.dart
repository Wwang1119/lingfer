import 'dart:io';
import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import 'legacy_folders.dart';
import 'legacy_scan_manifest.dart';
import 'v1_migration_models.dart';
import 'v1_sources.dart';

final legacyRecoveryProvider = Provider<LegacyRecovery>(
  (ref) => LegacyRecovery(),
);

extension PreservedItem on V1UnsupportedPreservedFile {
  bool get isScan => preservedPath.toLowerCase().endsWith('.lingfer_scan.json');
  String get label {
    final base = p.posix
        .basename(fileName.replaceAll(r'\', '/'))
        .replaceAll(_blocked, '')
        .trim();
    return base.isEmpty || base == '.' || base == '..'
        ? (isScan ? '旧扫描册' : '旧文件')
        : base;
  }
}

final _blocked = RegExp(r'[/\\:\x00-\x1f\x7f-\x9f\u202a-\u202e\u2066-\u2069]');
const _photoExtensions = {
  '.jpeg',
  '.jpg',
  '.png',
  '.heic',
  '.heif',
  '.webp',
  '.tif',
  '.tiff',
  '.bmp',
  '.gif',
};

/// No absolute path, OCR, or other pages are sent to a document picker.
class LegacyOriginal {
  const LegacyOriginal({
    required this.folder,
    required this.leaf,
    required this.size,
    required this.modified,
  });

  final LegacyFolder folder;
  final String leaf;
  final int size;
  final DateTime modified;

  bool get isImage =>
      _photoExtensions.contains(p.extension(leaf).toLowerCase());
  Map<String, Object> get _arguments => {
    'folder': folder.name,
    'leaf': leaf,
    'size': size,
    'modified': modified.millisecondsSinceEpoch ~/ 1000,
  };

  File _checked(LegacyFolders dirs) {
    final current = _readOriginal(dirs, folder, leaf, image: isImage);
    if (current == null ||
        current.size != size ||
        current.modified != modified) {
      throw const FormatException('Legacy source changed');
    }
    return File(p.join(dirs[folder]!.path, leaf));
  }
}

/// A null slot is retained for a missing page, so a picture is never offered
/// under the wrong page number.
typedef PreservedPages = List<LegacyOriginal?>;

class LegacyRecovery {
  LegacyRecovery({
    Future<LegacyFolders> Function() directories = legacyFolders,
    MethodChannel channel = const MethodChannel('lingfer/legacy_export'),
  }) : _directories = directories,
       _channel = channel;
  final Future<LegacyFolders> Function() _directories;
  final MethodChannel _channel;
  bool _busy = false;

  Future<PreservedPages> inspect(V1UnsupportedPreservedFile item) async {
    final roots = await _directories();
    return Isolate.run(() => _inspect(roots, item));
  }

  Future<bool> saveCopy(
    LegacyOriginal original, {
    required bool Function() current,
  }) async {
    if (_busy || !current()) return false;
    _busy = true;
    try {
      original._checked(await _directories());
      if (!current()) return false;
      final saved = await _channel.invokeMethod<bool>(
        'saveCopy',
        original._arguments,
      );
      if (saved == null) throw const FormatException('Missing copy result');
      return saved;
    } finally {
      _busy = false;
    }
  }

  Future<List<String>> localImages(List<LegacyOriginal> originals) async {
    if (originals.isEmpty || originals.any((item) => !item.isImage)) {
      throw const FormatException('Missing scan photos');
    }
    final dirs = await _directories();
    return Isolate.run(
      () => [for (final photo in originals) photo._checked(dirs).path],
    );
  }
}

PreservedPages _inspect(LegacyFolders roots, V1UnsupportedPreservedFile item) {
  final folder = _folder(roots, item.preservedPath);
  if (folder == null) return item.isScan ? [] : [null];
  final leaf = p.basename(item.preservedPath);
  if (!item.isScan) {
    return [_readOriginal(roots, folder, leaf, image: false)];
  }
  if (folder != LegacyFolder.scans && folder != LegacyFolder.documents) {
    return [];
  }
  final source = _direct(roots, folder, leaf);
  if (source == null) return [];
  final manifest = LegacyScanManifest.read(source);
  final result = <LegacyOriginal?>[];
  for (final page in manifest.pages) {
    final path = page.path;
    final group = path == null ? null : _folder(roots, path);
    result.add(
      group == null || path == null
          ? null
          : _readOriginal(roots, group, p.basename(path), image: true),
    );
  }
  return result;
}

/// Relocate an iOS sandbox only within the corresponding original directory.
/// Do not fall back to another folder or search by title.
LegacyFolder? _folder(LegacyFolders roots, String path) {
  if (!p.isAbsolute(path) ||
      path != p.normalize(path) ||
      path.contains(r'\') ||
      path.contains('\x00')) {
    return null;
  }
  final parent = p.dirname(path);
  for (final entry in roots.entries) {
    if (p.equals(parent, entry.value.absolute.path)) return entry.key;
  }
  final relocated = RegExp(
    r'/Containers/Data/Application/[^/]+/(Documents|Library/Application Support/Lingfer/(ImportedBooks|ScanBooks))$',
  ).firstMatch(parent);
  if (relocated == null) return null;
  return switch (relocated[2]) {
    'ImportedBooks' => LegacyFolder.imported,
    'ScanBooks' => LegacyFolder.scans,
    _ => LegacyFolder.documents,
  };
}

File? _direct(LegacyFolders roots, LegacyFolder folder, String leaf) {
  if (leaf.isEmpty || leaf.startsWith('.') || leaf.contains(_blocked)) {
    return null;
  }
  final dir = roots[folder];
  if (dir == null) return null;
  try {
    if (FileSystemEntity.isLinkSync(dir.path) ||
        folder != LegacyFolder.documents &&
            FileSystemEntity.isLinkSync(dir.parent.path)) {
      return null;
    }
    final file = File(p.join(dir.path, leaf));
    if (FileSystemEntity.typeSync(file.path, followLinks: false) !=
            FileSystemEntityType.file ||
        !p.equals(
          file.resolveSymbolicLinksSync(),
          p.join(dir.resolveSymbolicLinksSync(), leaf),
        )) {
      return null;
    }
    return file;
  } on FileSystemException {
    return null;
  }
}

LegacyOriginal? _readOriginal(
  LegacyFolders roots,
  LegacyFolder folder,
  String leaf, {
  required bool image,
}) {
  final ext = p.extension(leaf).toLowerCase();
  if (image
      ? !_photoExtensions.contains(ext)
      : !V1Sources.isUnsupportedExtension(ext)) {
    return null;
  }
  final stat = _direct(roots, folder, leaf)?.statSync();
  if (stat == null ||
      stat.type != FileSystemEntityType.file ||
      stat.size <= 0) {
    return null;
  }
  return LegacyOriginal(
    folder: folder,
    leaf: leaf,
    size: stat.size,
    modified: stat.modified,
  );
}
