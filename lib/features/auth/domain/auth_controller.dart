import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/auth_api_client.dart';
import '../data/auth_session_store.dart';
import 'auth_models.dart';

enum AuthStatus {
  initializing,
  signedOut,
  signedIn,
}

@immutable
class AuthState {
  const AuthState({
    required this.status,
    this.user,
    this.session,
    this.isBusy = false,
    this.statusBanner,
  });

  const AuthState.initializing() : this(status: AuthStatus.initializing);

  const AuthState.signedOut({String? statusBanner})
      : this(status: AuthStatus.signedOut, statusBanner: statusBanner);

  final AuthStatus status;
  final AuthUser? user;
  final AuthSession? session;
  final bool isBusy;
  final String? statusBanner;

  bool get isSignedIn => status == AuthStatus.signedIn && user != null;

  AuthState copyWith({
    AuthStatus? status,
    AuthUser? user,
    AuthSession? session,
    bool? isBusy,
    String? statusBanner,
    bool clearBanner = false,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: user ?? this.user,
      session: session ?? this.session,
      isBusy: isBusy ?? this.isBusy,
      statusBanner: clearBanner ? null : (statusBanner ?? this.statusBanner),
    );
  }
}

class AuthController extends Notifier<AuthState> {
  int _restoreEpoch = 0;

  @override
  AuthState build() {
    // Watch store and API client so test overrides rebuild cleanly.
    final store = ref.watch(authSessionStoreProvider);
    final api = ref.watch(authApiClientProvider);
    final epoch = ++_restoreEpoch;
    Future<void>.microtask(() => _restoreFromSecureStore(store, api, epoch));
    return const AuthState.initializing();
  }

  DateTime get _now => DateTime.now();

  Future<void> _restoreFromSecureStore(
    AuthSessionStore store,
    AuthApiClient api,
    int epoch,
  ) async {
    StoredAuthSnapshot? cached;
    try {
      cached = await store.readSnapshot();
    } catch (_) {
      // Secure store fault (e.g. locked Keychain / corrupted AndroidKeyStore)
      // must never block offline bookshelf, reading, lookup, or review (`G2`).
      if (epoch == _restoreEpoch) {
        state = const AuthState.signedOut();
      }
      return;
    }
    if (epoch != _restoreEpoch) return;

    if (cached == null || cached.session.isRefreshExpired(_now)) {
      if (cached != null) {
        try {
          await store.clear();
        } catch (_) {}
      }
      if (epoch == _restoreEpoch) {
        state = const AuthState.signedOut();
      }
      return;
    }

    // Optimistically restore signed-in UI from system secure storage immediately,
    // then validate / refresh against the server if configured.
    state = AuthState(
      status: AuthStatus.signedIn,
      user: cached.user,
      session: cached.session,
    );

    if (!api.isConfigured) {
      return;
    }

    try {
      if (cached.session.isAccessExpired(_now)) {
        final rotated = await api.refreshSession(cached.session.refreshToken);
        if (epoch != _restoreEpoch) return;
        await store.writeSnapshot(rotated);
        state = AuthState(
          status: AuthStatus.signedIn,
          user: rotated.user,
          session: rotated.session,
        );
        return;
      }

      try {
        final me = await api.getMe(cached.session.accessToken);
        if (epoch != _restoreEpoch) return;
        final updatedSession = cached.session.copyWithMeta(
          accessExpiresAtEpochSeconds: me.accessExpiresAt > 0
              ? me.accessExpiresAt
              : cached.session.accessExpiresAtEpochSeconds,
          refreshExpiresAtEpochSeconds: me.refreshExpiresAt > 0
              ? me.refreshExpiresAt
              : cached.session.refreshExpiresAtEpochSeconds,
        );
        final refreshedSnap = StoredAuthSnapshot(
          user: me.user,
          session: updatedSession,
        );
        await store.writeSnapshot(refreshedSnap);
        state = AuthState(
          status: AuthStatus.signedIn,
          user: me.user,
          session: updatedSession,
        );
      } on AuthException catch (err) {
        if (!err.isUnauthorized) rethrow;
        // Access token expired or rotated -> attempt one refresh
        final rotated = await api.refreshSession(cached.session.refreshToken);
        if (epoch != _restoreEpoch) return;
        await store.writeSnapshot(rotated);
        state = AuthState(
          status: AuthStatus.signedIn,
          user: rotated.user,
          session: rotated.session,
        );
      }
    } on AuthException catch (err) {
      if (epoch != _restoreEpoch) return;
      if (err.isUnauthorized) {
        try {
          await store.clear();
        } catch (_) {}
        state = const AuthState.signedOut(
          statusBanner: '登录会话已过期或已退出，请重新登录',
        );
      }
      // On offline/network/5xx errors, keep the locally stored non-expired session active
      // so offline book reading & local profile display stay uninterrupted (`G2`).
    } catch (_) {
      // Any unexpected secure-store write error or transport fault during
      // background session validation must never disrupt local reading (`G2`).
    }
  }

  Future<EmailChallengeTicket> requestChallenge(String email) {
    return ref.read(authApiClientProvider).requestEmailChallenge(email);
  }

  Future<AuthUser> verifyAndSignIn({
    required String email,
    required String code,
    String? challengeId,
  }) async {
    final api = ref.read(authApiClientProvider);
    final store = ref.read(authSessionStoreProvider);
    _restoreEpoch++;
    final snapshot = await api.verifyEmailChallenge(
      email: email,
      code: code,
      challengeId: challengeId,
    );
    await store.writeSnapshot(snapshot);
    state = AuthState(
      status: AuthStatus.signedIn,
      user: snapshot.user,
      session: snapshot.session,
    );
    return snapshot.user;
  }

  /// Revokes server session best-effort and unconditionally clears local secure session.
  /// All on-device books, reading progress, vocabulary, and highlights remain intact.
  Future<void> signOut() async {
    final currentSession = state.session;
    final api = ref.read(authApiClientProvider);
    final store = ref.read(authSessionStoreProvider);
    _restoreEpoch++;
    state = state.copyWith(isBusy: true, clearBanner: true);
    try {
      if (currentSession != null && api.isConfigured) {
        await api.logout(
          accessToken: currentSession.accessToken,
          refreshToken: currentSession.refreshToken,
        );
      }
    } catch (_) {
      // Even when offline or already revoked remotely, local sign-out must succeed cleanly.
    } finally {
      await store.clear();
      state = const AuthState.signedOut();
    }
  }

  /// Initiates server-side account deletion (`DELETE /v1/me`) and clears local session.
  /// Local books and vocabulary stay on device.
  Future<void> deleteAccount() async {
    var currentSession = state.session;
    if (currentSession == null) {
      await ref.read(authSessionStoreProvider).clear();
      state = const AuthState.signedOut();
      return;
    }

    final api = ref.read(authApiClientProvider);
    final store = ref.read(authSessionStoreProvider);
    state = state.copyWith(isBusy: true, clearBanner: true);
    try {
      if (currentSession.isAccessExpired(_now)) {
        final rotated = await api.refreshSession(currentSession.refreshToken);
        await store.writeSnapshot(rotated);
        currentSession = rotated.session;
      }
      try {
        await api.deleteAccount(currentSession.accessToken);
      } on AuthException catch (err) {
        if (!err.isUnauthorized) rethrow;
        final rotated = await api.refreshSession(currentSession.refreshToken);
        await store.writeSnapshot(rotated);
        await api.deleteAccount(rotated.session.accessToken);
      }
      _restoreEpoch++;
      await store.clear();
      state = const AuthState.signedOut(
        statusBanner: '云端语渡账号已注销，本机书籍与学习记录仍保留在当前设备',
      );
    } catch (_) {
      state = state.copyWith(isBusy: false);
      rethrow;
    }
  }

  void clearBanner() {
    if (state.statusBanner != null) {
      state = state.copyWith(clearBanner: true);
    }
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);
