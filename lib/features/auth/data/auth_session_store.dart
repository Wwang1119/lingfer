import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../domain/auth_models.dart';

const String _kSessionSecretKey = 'lingfer_auth_session_v1';

/// System secure storage contract backed by iOS Keychain / Android KeyStore.
abstract interface class AuthSessionStore {
  Future<StoredAuthSnapshot?> readSnapshot();
  Future<void> writeSnapshot(StoredAuthSnapshot snapshot);
  Future<void> clear();
}

/// Production store bridging to `lingfer/secure_auth_store` on iOS (Keychain)
/// and Android (AndroidKeyStore AES-256-GCM), with in-process fallback for headless tests.
class MethodChannelAuthSessionStore implements AuthSessionStore {
  MethodChannelAuthSessionStore({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('lingfer/secure_auth_store');

  final MethodChannel _channel;
  String _fallbackMemory = '';

  @override
  Future<StoredAuthSnapshot?> readSnapshot() async {
    String raw = '';
    try {
      raw =
          (await _channel.invokeMethod<String>('readSecret', <String, dynamic>{
            'key': _kSessionSecretKey,
          }))?.trim() ??
          '';
    } on MissingPluginException {
      if (!kDebugMode) rethrow;
      raw = _fallbackMemory;
    } on PlatformException {
      raw = '';
    }
    if (raw.isEmpty) {
      return null;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return StoredAuthSnapshot.fromJson(decoded);
      }
    } catch (_) {
      await clear();
    }
    return null;
  }

  @override
  Future<void> writeSnapshot(StoredAuthSnapshot snapshot) async {
    final encoded = jsonEncode(snapshot.toJson());
    try {
      await _channel.invokeMethod<void>('writeSecret', <String, dynamic>{
        'key': _kSessionSecretKey,
        'value': encoded,
      });
    } on MissingPluginException {
      if (!kDebugMode) rethrow;
      // Only headless tests without a native host keep a fallback.
      _fallbackMemory = encoded;
    }
  }

  @override
  Future<void> clear() async {
    _fallbackMemory = '';
    try {
      await _channel.invokeMethod<void>('deleteSecret', <String, dynamic>{
        'key': _kSessionSecretKey,
      });
    } on MissingPluginException {
      if (!kDebugMode) rethrow;
      // Headless widget tests.
    }
  }
}

/// Deterministic in-memory secure store useful for simulating cold restarts in tests.
class InMemoryAuthSessionStore implements AuthSessionStore {
  String? rawJson;

  @override
  Future<StoredAuthSnapshot?> readSnapshot() async {
    final raw = rawJson;
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic>
          ? StoredAuthSnapshot.fromJson(decoded)
          : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> writeSnapshot(StoredAuthSnapshot snapshot) async {
    rawJson = jsonEncode(snapshot.toJson());
  }

  @override
  Future<void> clear() async {
    rawJson = null;
  }
}

/// Shared preferences carry only a non-sensitive pending-delete bit. A
/// failed secure delete cannot silently restore a previous local profile.
class RecoverableAuthStore implements AuthSessionStore {
  RecoverableAuthStore(this._secure, this._preferences);
  final AuthSessionStore _secure;
  final SharedPreferences _preferences;
  static const _pending = 'lingfer.v2.pending_auth_cleanup';
  bool get _blocked => _preferences.get(_pending) != null;

  Future<void> _finishClear() async {
    await _secure.clear();
    if (_blocked && !await _preferences.remove(_pending)) {
      throw const AuthCleanupRequired();
    }
  }

  @override
  Future<void> clear() async {
    try {
      await _preferences.setBool(_pending, true);
    } catch (_) {
      // Still attempt native deletion if preference storage is unavailable.
    }
    await _finishClear();
  }

  @override
  Future<StoredAuthSnapshot?> readSnapshot() async {
    if (!_blocked) return _secure.readSnapshot();
    try {
      await _finishClear();
    } catch (_) {
      throw const AuthCleanupRequired();
    }
    return null;
  }

  @override
  Future<void> writeSnapshot(StoredAuthSnapshot snapshot) async {
    // A fresh, verified login may replace a blocked session. Finish pending
    // cleanup first so the next launch never deletes the new credentials.
    if (_blocked) await _finishClear();
    await _secure.writeSnapshot(snapshot);
  }
}

class AuthCleanupRequired implements Exception {
  const AuthCleanupRequired();
}

final authSessionStoreProvider = Provider<AuthSessionStore>((ref) {
  final secure = MethodChannelAuthSessionStore();
  final preferences = ref.watch(sharedPreferencesProvider);
  return preferences == null
      ? secure
      : RecoverableAuthStore(secure, preferences);
});
