import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Centralizes managed book & cover relative path storage and resolution.
///
/// Storing relative filenames (e.g. `<bookId>.pdf`, `<bookId>_cover.png`) inside
/// SQLite prevents broken file references when iOS rotates the app sandbox
/// container UUID across reinstalls/updates, while preserving transparent
/// fallback resolution for legacy absolute paths and unit-test fixtures.
abstract final class BookStoragePaths {
  static const String managedSubdir = 'LingferV2/Books';
  static const String scanLogicalScheme = 'scan://';

  static bool validManagedId(String id) =>
      RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(id);

  static String? _cachedBooksRootPath;

  static String? get booksRootPath => _cachedBooksRootPath;

  /// Initializes and caches `<AppSupport>/LingferV2/Books` at app bootstrap.
  static Future<Directory> initialize() async {
    final support = await getApplicationSupportDirectory();
    final dir = Directory(p.join(support.path, 'LingferV2', 'Books'));
    await dir.create(recursive: true);
    _cachedBooksRootPath = dir.path;
    return dir;
  }

  /// Registers the active books directory (also used by custom `storageDirProvider` in tests).
  static void setBooksRootPath(String path) {
    if (path.trim().isNotEmpty) {
      _cachedBooksRootPath = p.normalize(path.trim());
    }
  }

  /// Converts a file path inside [booksRoot] to a clean relative path for SQLite storage.
  static String toStoredRelativePath(String pathOrName, {String? booksRoot}) {
    final trimmed = pathOrName.trim();
    if (trimmed.isEmpty || trimmed.startsWith(scanLogicalScheme)) {
      return trimmed;
    }
    if (!p.isAbsolute(trimmed)) {
      return _stripLeadingManagedPrefix(
        p.posix.normalize(trimmed.replaceAll(r'\', '/')),
      );
    }

    final activeRoot = booksRoot ?? _cachedBooksRootPath;
    if (activeRoot != null && activeRoot.isNotEmpty) {
      final normRoot = p.normalize(activeRoot);
      final normTarget = p.normalize(trimmed);
      if (p.isWithin(normRoot, normTarget)) {
        return p.relative(normTarget, from: normRoot).replaceAll(r'\', '/');
      }
    }

    // Legacy absolute path from a rotated iOS container containing `LingferV2/Books/<name>`
    final normalizedSlashes = trimmed.replaceAll(r'\', '/');
    const marker = '/$managedSubdir/';
    final markerIdx = normalizedSlashes.lastIndexOf(marker);
    if (markerIdx >= 0) {
      final rel = normalizedSlashes.substring(markerIdx + marker.length);
      if (rel.isNotEmpty) {
        return rel;
      }
    }

    return trimmed;
  }

  /// Resolves a stored SQLite `filePath` or `coverPath` (relative or legacy absolute)
  /// to an absolute local filesystem path in the active container.
  static String? resolvePath(String? storedPath, {String? booksRoot}) {
    if (storedPath == null) return null;
    final trimmed = storedPath.trim();
    if (trimmed.isEmpty || trimmed.startsWith(scanLogicalScheme)) {
      return null;
    }

    final activeRoot = booksRoot ?? _cachedBooksRootPath;

    if (!p.isAbsolute(trimmed)) {
      final cleanedRel = p.posix.normalize(
        _stripLeadingManagedPrefix(trimmed.replaceAll(r'\', '/')),
      );
      if (cleanedRel == '.' ||
          cleanedRel == '..' ||
          cleanedRel.startsWith('../') ||
          p.posix.isAbsolute(cleanedRel)) {
        return null;
      }
      if (activeRoot != null && activeRoot.isNotEmpty) {
        return p.join(activeRoot, cleanedRel);
      }
      return cleanedRel;
    }

    // Legacy absolute path or unit-test fixture path:
    // 1. If the exact absolute path still exists on disk, use it directly.
    if (File(trimmed).existsSync()) {
      return trimmed;
    }

    // 2. If iOS rotated the container UUID, re-anchor the filename under activeRoot.
    if (activeRoot != null && activeRoot.isNotEmpty) {
      final candidate = p.join(activeRoot, p.basename(trimmed));
      return candidate;
    }

    return trimmed;
  }

  static File? resolveFile(String? storedPath, {String? booksRoot}) {
    final resolved = resolvePath(storedPath, booksRoot: booksRoot);
    return resolved == null ? null : File(resolved);
  }

  static String _stripLeadingManagedPrefix(String rel) {
    const prefix = '$managedSubdir/';
    if (rel.startsWith(prefix)) {
      return rel.substring(prefix.length);
    }
    return rel;
  }
}
