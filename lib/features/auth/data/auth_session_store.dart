import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
      raw = (await _channel.invokeMethod<String>(
                'readSecret',
                <String, dynamic>{'key': _kSessionSecretKey},
              ))
              ?.trim() ??
          '';
    } on MissingPluginException {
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
    _fallbackMemory = encoded;
    try {
      await _channel.invokeMethod<void>(
        'writeSecret',
        <String, dynamic>{
          'key': _kSessionSecretKey,
          'value': encoded,
        },
      );
    } on MissingPluginException {
      // Headless widget tests without platform host keep `_fallbackMemory`.
    }
  }

  @override
  Future<void> clear() async {
    _fallbackMemory = '';
    try {
      await _channel.invokeMethod<void>(
        'deleteSecret',
        <String, dynamic>{'key': _kSessionSecretKey},
      );
    } on MissingPluginException {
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

final authSessionStoreProvider = Provider<AuthSessionStore>((ref) {
  return MethodChannelAuthSessionStore();
});
