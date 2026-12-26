import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

final sharedPreferencesProvider = Provider<SharedPreferences?>((ref) => null);

extension StoredSetting on SharedPreferences {
  /// One corrupted value must not prevent the shelf or other controls loading.
  T? stored<T>(String key) {
    if (!containsKey(key)) return null;
    final value = get(key);
    return value is T ? value : null;
  }
}

class _Change {
  const _Change(this.key, this.value);
  final String key;
  final Object? value;

  Future<bool> write(SharedPreferences prefs) => switch (value) {
    null => prefs.remove(key),
    final String text => prefs.setString(key, text),
    final bool enabled => prefs.setBool(key, enabled),
    final int level => prefs.setInt(key, level),
    final double size => prefs.setDouble(key, size),
    _ => throw ArgumentError('Unsupported setting'),
  };
}

/// Visual and reading preferences apply immediately. Serialize writes so a
/// delayed response cannot overwrite the latest selection. Authentication,
/// learning consent and migration checkpoints use their own durable stores.
class SettingWrites extends Notifier<int> {
  final _latest = <String, _Change>{};
  final _failed = <String, _Change>{};
  Future<void> _tail = Future.value();
  Future<void>? _retrying;

  @override
  int build() => 0;

  Future<void> put(String key, Object? value) {
    final prefs = ref.read(sharedPreferencesProvider);
    if (prefs == null) return Future.value();
    final change = _Change(key, value);
    _latest[key] = change;
    _tail = _tail.then((_) => _flush(change, prefs));
    return _tail;
  }

  Future<void> _flush(_Change change, SharedPreferences prefs) async {
    final key = change.key;
    if (!identical(_latest[key], change)) return;
    var saved = false;
    try {
      saved = await change.write(prefs);
    } catch (_) {
      // Retain the desired setting so the current screen can retry.
    }
    if (!ref.mounted || !identical(_latest[key], change)) return;
    _latest.remove(key);
    if (saved) {
      _failed.remove(key);
    } else {
      _failed[key] = change;
    }
    state = _failed.length;
  }

  Future<void> retry() => _retrying ??= _retry().whenComplete(() {
    _retrying = null;
  });

  Future<void> _retry() async {
    final failed = List.of(_failed.values);
    for (final change in failed) {
      if (!ref.mounted) return;
      if (_latest.containsKey(change.key) ||
          !identical(_failed[change.key], change)) {
        continue;
      }
      await put(change.key, change.value);
    }
  }
}

final settingWritesProvider = NotifierProvider<SettingWrites, int>(
  SettingWrites.new,
);
