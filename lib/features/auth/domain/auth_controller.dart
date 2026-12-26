import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/auth_strings.dart';
import '../data/auth_api_client.dart';
import '../data/auth_session_store.dart';
import 'auth_models.dart';

enum AuthStatus { initializing, signedOut, signedIn }

@immutable
class AuthState {
  const AuthState({
    required this.status,
    this.user,
    this.session,
    this.isBusy = false,
    this.serverVerified = false,
    this.statusBanner,
  });

  const AuthState.initializing() : this(status: AuthStatus.initializing);

  const AuthState.signedOut({String? statusBanner})
    : this(status: AuthStatus.signedOut, statusBanner: statusBanner);

  final AuthStatus status;
  final AuthUser? user;
  final AuthSession? session;
  final bool isBusy;
  final bool serverVerified;
  final String? statusBanner;

  bool get isSignedIn => status == AuthStatus.signedIn && user != null;

  AuthState copyWith({
    AuthStatus? status,
    AuthUser? user,
    AuthSession? session,
    bool? isBusy,
    bool? serverVerified,
    String? statusBanner,
    bool clearBanner = false,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: user ?? this.user,
      session: session ?? this.session,
      isBusy: isBusy ?? this.isBusy,
      serverVerified: serverVerified ?? this.serverVerified,
      statusBanner: clearBanner ? null : (statusBanner ?? this.statusBanner),
    );
  }
}

class AuthController extends Notifier<AuthState> {
  int _epoch = 0;
  Future<void> _storeTail = Future.value();
  Future<StoredAuthSnapshot>? _validation;
  static const _stale = AuthException(
    code: AuthErrorCode.unauthorized,
    userMessage: '登录状态已变化，请重新确认。',
  );

  @override
  AuthState build() {
    final store = ref.watch(authSessionStoreProvider);
    final api = ref.watch(authApiClientProvider);
    final epoch = _invalidate();
    ref.onDispose(_invalidate);
    Future.microtask(() => _restore(store, api, epoch));
    return const AuthState.initializing();
  }

  int _invalidate() {
    _validation = null;
    return ++_epoch;
  }

  void _check(int epoch) {
    if (epoch != _epoch || !ref.mounted) throw _stale;
  }

  // Even a keychain write already in flight must finish before a later
  // clear, and an old clear must never delete a subsequent sign-in.
  Future<void> _store(int epoch, Future<void> Function() work) {
    final current = _storeTail.then((_) async {
      _check(epoch);
      await work();
      _check(epoch);
    });
    _storeTail = current.catchError((Object _) {});
    return current;
  }

  Future<void> _forget(
    AuthSessionStore store,
    int epoch, {
    String? banner,
  }) async {
    try {
      await _store(epoch, store.clear);
    } catch (_) {
      banner = LingferAuthStrings.cleanupPending;
    }
    if (epoch == _epoch && ref.mounted) {
      state = AuthState.signedOut(statusBanner: banner);
    }
  }

  Future<void> _restore(
    AuthSessionStore store,
    AuthApiClient api,
    int epoch,
  ) async {
    try {
      _check(epoch);
      // A read may need to finish a prior secure delete. Serialize it with
      // subsequent logins, so a delayed cleanup cannot remove a fresh session.
      late final StoredAuthSnapshot? restored;
      await _store(epoch, () async {
        restored = await store.readSnapshot();
      });
      final snapshot = restored;
      if (snapshot == null) {
        state = const AuthState.signedOut();
        return;
      }
      if (snapshot.session.isRefreshExpired(DateTime.now()) ||
          !snapshot.user.isActive) {
        await _forget(store, epoch);
        return;
      }
      // Cached identity allows offline reading, never authorizes a new sync.
      state = AuthState(
        status: AuthStatus.signedIn,
        user: snapshot.user,
        session: snapshot.session,
      );
      if (api.isConfigured) await verifiedSession();
    } catch (error) {
      if (epoch == _epoch &&
          ref.mounted &&
          state.status == AuthStatus.initializing) {
        state = AuthState.signedOut(
          statusBanner: error is AuthCleanupRequired
              ? LingferAuthStrings.cleanupPending
              : null,
        );
      }
      // A temporary offline or keychain failure must not lock out local books.
    }
  }

  Future<EmailChallengeTicket> requestChallenge(String email) =>
      ref.read(authApiClientProvider).requestEmailChallenge(email);

  Future<void> _accept(
    StoredAuthSnapshot snapshot,
    AuthSessionStore store,
    int epoch,
  ) async {
    await _store(epoch, () => store.writeSnapshot(snapshot));
    _check(epoch);
    state = AuthState(
      status: AuthStatus.signedIn,
      user: snapshot.user,
      session: snapshot.session,
      serverVerified: true,
      isBusy: state.isBusy,
    );
  }

  Future<AuthUser> verifyAndSignIn({
    required String email,
    required String code,
    String? challengeId,
  }) async {
    if (state.isBusy) throw _stale;
    final api = ref.read(authApiClientProvider);
    final store = ref.read(authSessionStoreProvider);
    final epoch = _invalidate();
    try {
      final snapshot = await api.verifyEmailChallenge(
        email: email,
        code: code,
        challengeId: challengeId,
      );
      _check(epoch);
      await _accept(snapshot, store, epoch);
      return snapshot.user;
    } finally {
      if (epoch == _epoch &&
          ref.mounted &&
          state.status == AuthStatus.initializing) {
        state = const AuthState.signedOut();
      }
    }
  }

  /// Coalesce a cold-start check, a sync request and any token refresh.
  /// The returned identity is always confirmed by the server.
  Future<StoredAuthSnapshot> verifiedSession({
    bool forceRefresh = false,
  }) async {
    final session = state.session;
    final user = state.user;
    if (session == null || user == null) throw _stale;
    if (_validation != null) return _validation!;
    if (!forceRefresh &&
        state.serverVerified &&
        !session.isAccessExpired(DateTime.now())) {
      return StoredAuthSnapshot(user: user, session: session);
    }
    final job = _validate(user, session, _epoch, forceRefresh);
    _validation = job;
    try {
      return await job;
    } finally {
      if (identical(job, _validation)) _validation = null;
    }
  }

  Future<StoredAuthSnapshot> _validate(
    AuthUser user,
    AuthSession session,
    int epoch,
    bool forceRefresh,
  ) async {
    final api = ref.read(authApiClientProvider);
    final store = ref.read(authSessionStoreProvider);
    try {
      if (session.isRefreshExpired(DateTime.now())) throw _stale;
      StoredAuthSnapshot? result;
      if (!forceRefresh && !session.isAccessExpired(DateTime.now())) {
        try {
          final me = await api.getMe(session.accessToken);
          _check(epoch);
          result = StoredAuthSnapshot(
            user: me.user,
            session: session.copyWithMeta(
              accessExpiresAtEpochSeconds: me.accessExpiresAt > 0
                  ? me.accessExpiresAt
                  : session.accessExpiresAtEpochSeconds,
              refreshExpiresAtEpochSeconds: me.refreshExpiresAt > 0
                  ? me.refreshExpiresAt
                  : session.refreshExpiresAtEpochSeconds,
            ),
          );
        } on AuthException catch (err) {
          if (!err.isUnauthorized) rethrow;
        }
      }
      _check(epoch);
      result ??= await api.refreshSession(session.refreshToken);
      _check(epoch);
      if (result.user.id != user.id || !result.user.isActive) throw _stale;
      await _accept(result, store, epoch);
      _check(epoch);
      return result;
    } on AuthException catch (error) {
      if (error.isUnauthorized && epoch == _epoch && ref.mounted) {
        await _forget(store, epoch, banner: '登录会话已过期或已退出，请重新登录');
      }
      rethrow;
    }
  }

  Future<void> signOut() async {
    final session = state.session;
    final api = ref.read(authApiClientProvider);
    final store = ref.read(authSessionStoreProvider);
    final epoch = _invalidate();
    state = state.copyWith(
      isBusy: true,
      serverVerified: false,
      clearBanner: true,
    );
    if (session != null && api.isConfigured) {
      // A temporarily unreachable server cannot hold the local session open.
      unawaited(
        api
            .logout(
              accessToken: session.accessToken,
              refreshToken: session.refreshToken,
            )
            .catchError((Object _) {}),
      );
    }
    await _forget(store, epoch);
  }

  /// Only a server-confirmed deletion may clear the local signed-in identity.
  Future<void> deleteAccount() async {
    if (state.isBusy || !state.isSignedIn) throw _stale;
    final api = ref.read(authApiClientProvider);
    final store = ref.read(authSessionStoreProvider);
    final epoch = _epoch;
    state = state.copyWith(isBusy: true, clearBanner: true);
    try {
      var snapshot = await verifiedSession();
      _check(epoch);
      try {
        await api.deleteAccount(snapshot.session.accessToken);
      } on AuthException catch (err) {
        if (!err.isUnauthorized) rethrow;
        _check(epoch);
        snapshot = await verifiedSession(forceRefresh: true);
        _check(epoch);
        await api.deleteAccount(snapshot.session.accessToken);
      }
      _check(epoch);
      await _forget(store, _invalidate(), banner: '云端语渡账号已注销，本机资料仍保留在当前设备');
    } finally {
      if (ref.mounted && epoch == _epoch && state.isBusy) {
        state = state.copyWith(isBusy: false);
      }
    }
  }

  void clearBanner() {
    if (state.statusBanner != null) state = state.copyWith(clearBanner: true);
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);
