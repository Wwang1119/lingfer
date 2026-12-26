import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/db/app_database.dart';
import '../../../core/storage/app_preferences.dart';
import '../../../core/storage/preference_write.dart';
import '../../learning_sync/domain/learning_scope.dart';

String _digest(List<Object?> fields) =>
    sha256.convert(utf8.encode(jsonEncode(fields))).toString();
String _owner(String? profile) => _digest(['shelf', profile]);

/// A replacement scan with the same id must not receive interrupted pages.
String _identity(Book book) => _digest([
  'scan',
  book.id,
  book.filePath,
  book.addedAt.toUtc().microsecondsSinceEpoch,
]);

/// A process-local proposal, never an instruction to start OCR or sync.
class RecoveredPhotos {
  const RecoveredPhotos._(this._shelf, this._target, this.paths, this.missing);
  final String _shelf;
  final String? _target;
  final List<String> paths;
  final int missing;

  bool get append => _target != null;
  bool belongsTo(String? profile) => _shelf == _owner(profile);
  bool accepts(Book book) =>
      book.sourceType == 'scan' && _identity(book) == _target;
}

typedef LostImages = Future<List<String>> Function();

/// Android may destroy the activity during camera or gallery selection. The
/// plugin owns its temporary files. Only record the destination, never names,
/// paths, tokens, titles, language choices or network consent.
class ScanRecovery {
  ScanRecovery({
    required this.preferences,
    required this.readLost,
    this.cacheDirectory = getTemporaryDirectory,
    this.now = DateTime.now,
  });
  final SharedPreferences preferences;
  final LostImages readLost;
  final Future<Directory> Function() cacheDirectory;
  final DateTime Function() now;
  static const markerKey = 'lingfer.scan.pending.v1';
  static final _hash = RegExp(r'^[0-9a-f]{64}$');
  Future<void>? _startup;
  RecoveredPhotos? _pending;
  bool _picking = false;

  Future<void> start() => _startup ??= _restore();

  Future<RecoveredPhotos?> forShelf(String? profile) async {
    await start();
    final item = _pending;
    return item != null && item.belongsTo(profile) ? item : null;
  }

  bool consume(RecoveredPhotos item, String? profile) {
    if (!identical(item, _pending) || !item.belongsTo(profile)) return false;
    _pending = null;
    return true;
  }

  Future<void> _clear() async {
    try {
      if (preferences.containsKey(markerKey)) {
        await writePreferenceChecked(
          preferences,
          () => preferences.remove(markerKey),
        );
      }
    } catch (_) {
      // The plugin's result is one-shot. A marker alone cannot start a scan.
    }
  }

  Future<List<String>> pick({
    required String? profile,
    Book? target,
    required LostImages open,
    required bool Function() current,
  }) async {
    if (_picking) return const [];
    _picking = true;
    try {
      await start();
      if (!current()) return const [];
      if (target != null && target.sourceType != 'scan') return const [];
      final marker = jsonEncode({
        'shelf': _owner(profile),
        if (target != null) 'target': _identity(target),
        'at': now().millisecondsSinceEpoch,
      });
      try {
        await writePreferenceChecked(
          preferences,
          () => preferences.setString(markerKey, marker),
        );
      } catch (_) {
        // Storage trouble may disable recovery. A stale destination is unsafe.
        await _clear();
        if (preferences.containsKey(markerKey)) rethrow;
      }
      if (!current()) return const [];
      final paths = await open();
      return current() ? paths : const [];
    } finally {
      await _clear();
      _picking = false;
    }
  }

  ({String shelf, String? target})? _readMarker() {
    try {
      final raw = preferences.getString(markerKey);
      if (raw == null || raw.length > 300) return null;
      final info = jsonDecode(raw);
      if (info is! Map) return null;
      final shelf = info['shelf'], target = info['target'], at = info['at'];
      if (shelf is! String || !_hash.hasMatch(shelf) || at is! int) return null;
      if (info.containsKey('target') &&
          (target is! String || !_hash.hasMatch(target))) {
        return null;
      }
      final age = now().millisecondsSinceEpoch - at;
      if (age < 0 || age > const Duration(hours: 24).inMilliseconds) {
        return null;
      }
      return (shelf: shelf, target: target as String?);
    } catch (_) {
      return null;
    }
  }

  Future<void> _restore() async {
    final marker = _readMarker();
    try {
      // Drain once even when the preceding request is missing or expired.
      final selected = await readLost().timeout(const Duration(seconds: 8));
      if (marker == null || selected.isEmpty) return;
      final dir = await cacheDirectory();
      final root = await dir.resolveSymbolicLinks();
      final paths = <String>[];
      for (final path in selected) {
        try {
          if (!p.isAbsolute(path) ||
              !p.isWithin(dir.path, path) ||
              await FileSystemEntity.type(path, followLinks: false) !=
                  FileSystemEntityType.file) {
            continue;
          }
          final file = File(path);
          final resolved = await file.resolveSymbolicLinks();
          if (!p.equals(
                resolved,
                p.join(root, p.relative(path, from: dir.path)),
              ) ||
              await file.length() == 0) {
            continue;
          }
          paths.add(path);
        } on FileSystemException {
          // The cache can be reclaimed between reading and checking a page.
        }
      }
      _pending = RecoveredPhotos._(
        marker.shelf,
        marker.target,
        List.unmodifiable(paths),
        selected.length - paths.length,
      );
    } catch (_) {
      if (marker != null) {
        _pending = RecoveredPhotos._(marker.shelf, marker.target, const [], 0);
      }
    } finally {
      await _clear();
    }
  }
}

final scanRecoveryProvider = Provider<ScanRecovery?>((ref) {
  if (!Platform.isAndroid) return null;
  final prefs = ref.watch(sharedPreferencesProvider);
  if (prefs == null) return null;
  return ScanRecovery(
    preferences: prefs,
    readLost: () async {
      final lost = await ImagePicker().retrieveLostData();
      if (lost.isEmpty) return const [];
      if (lost.exception != null) throw lost.exception!;
      if (lost.type != RetrieveType.image) return const [];
      return [for (final file in lost.files ?? const <XFile>[]) file.path];
    },
  );
});
final recoveredPhotosProvider = FutureProvider<RecoveredPhotos?>((ref) async {
  final inbox = ref.watch(scanRecoveryProvider);
  if (inbox == null) return null;
  return inbox.forShelf(ref.watch(activeProfileProvider));
});
