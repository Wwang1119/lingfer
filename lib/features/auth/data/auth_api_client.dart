import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../domain/auth_models.dart';

/// Independent compile-time account API base URL (`--dart-define=AUTH_BASE_URL=...`).
/// Completely decoupled from `DEEPSEEK_PROXY_URL` (`AiClient`).
const String kCompiledAuthBaseUrl = String.fromEnvironment('AUTH_BASE_URL');

class AuthApiClient {
  AuthApiClient({
    http.Client? httpClient,
    String? baseUrl,
    Duration timeout = const Duration(seconds: 12),
    DateTime Function()? clock,
  })  : _httpClient = httpClient ?? http.Client(),
        _baseUrl = _normalizeBaseUrl(baseUrl ?? kCompiledAuthBaseUrl),
        _timeout = timeout,
        _clock = clock ?? DateTime.now;

  final http.Client _httpClient;
  final String _baseUrl;
  final Duration _timeout;
  final DateTime Function() _clock;

  String get baseUrl => _baseUrl;
  bool get isConfigured => _baseUrl.isNotEmpty;

  static String _normalizeBaseUrl(String raw) {
    var trimmed = raw.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      return '';
    }
    if (uri.scheme == 'https') return trimmed;

    final isLoopback =
        uri.host == 'localhost' || uri.host == '127.0.0.1' || uri.host == '::1';
    return kDebugMode && uri.scheme == 'http' && isLoopback ? trimmed : '';
  }

  Uri _endpoint(String path) {
    if (!isConfigured) {
      throw const AuthException(
        code: AuthErrorCode.unconfigured,
        userMessage: '当前构建未配置账号服务地址（AUTH_BASE_URL）',
      );
    }
    return Uri.parse('$_baseUrl$path');
  }

  Future<EmailChallengeTicket> requestEmailChallenge(String email) async {
    final normalized = email.trim().toLowerCase();
    if (!isPlausibleEmail(normalized)) {
      throw const AuthException(
        code: AuthErrorCode.invalidEmail,
        userMessage: '请输入格式正确的邮箱地址',
      );
    }

    final json = await _sendJson(
      method: 'POST',
      path: '/v1/auth/email/challenges',
      body: <String, dynamic>{'email': normalized},
    );

    return EmailChallengeTicket(
      challengeId: (json['challenge_id'] as String? ?? '').trim(),
      email: normalized,
      maskedEmail: (json['masked_email'] as String? ?? normalized).trim(),
      expiresInSeconds: (json['expires_in_seconds'] as num?)?.toInt() ?? 600,
      resendAfterSeconds: (json['resend_after_seconds'] as num?)?.toInt() ?? 60,
      issuedAt: _clock(),
    );
  }

  Future<StoredAuthSnapshot> verifyEmailChallenge({
    required String email,
    required String code,
    String? challengeId,
  }) async {
    final normalized = email.trim().toLowerCase();
    final digits = code.trim();
    final json = await _sendJson(
      method: 'POST',
      path: '/v1/auth/email/verify',
      body: <String, dynamic>{
        'email': normalized,
        'code': digits,
        if (challengeId != null && challengeId.isNotEmpty)
          'challenge_id': challengeId,
      },
    );
    return StoredAuthSnapshot.fromJson(json);
  }

  Future<({AuthUser user, int accessExpiresAt, int refreshExpiresAt})> getMe(
    String accessToken,
  ) async {
    final json = await _sendJson(
      method: 'GET',
      path: '/v1/me',
      accessToken: accessToken,
    );
    final userMap = json['user'];
    final sessionMap = json['session'];
    if (userMap is! Map<String, dynamic>) {
      throw const AuthException(
        code: AuthErrorCode.serverError,
        userMessage: '账号服务返回格式异常',
      );
    }
    final user = AuthUser.fromJson(userMap);
    final accessExp = sessionMap is Map<String, dynamic>
        ? (sessionMap['access_expires_at'] as num?)?.toInt() ?? 0
        : 0;
    final refreshExp = sessionMap is Map<String, dynamic>
        ? (sessionMap['refresh_expires_at'] as num?)?.toInt() ?? 0
        : 0;
    return (
      user: user,
      accessExpiresAt: accessExp,
      refreshExpiresAt: refreshExp,
    );
  }

  Future<StoredAuthSnapshot> refreshSession(String refreshToken) async {
    final json = await _sendJson(
      method: 'POST',
      path: '/v1/auth/refresh',
      body: <String, dynamic>{'refresh_token': refreshToken},
    );
    return StoredAuthSnapshot.fromJson(json);
  }

  Future<void> logout({
    required String accessToken,
    String? refreshToken,
  }) async {
    await _sendJson(
      method: 'POST',
      path: '/v1/auth/logout',
      accessToken: accessToken,
      body: <String, dynamic>{
        if (refreshToken != null && refreshToken.isNotEmpty)
          'refresh_token': refreshToken,
      },
    );
  }

  Future<void> deleteAccount(String accessToken) async {
    await _sendJson(
      method: 'DELETE',
      path: '/v1/me',
      accessToken: accessToken,
    );
  }

  Future<Map<String, dynamic>> _sendJson({
    required String method,
    required String path,
    Map<String, dynamic>? body,
    String? accessToken,
  }) async {
    final uri = _endpoint(path);
    final headers = <String, String>{
      'Accept': 'application/json',
      if (body != null) 'Content-Type': 'application/json; charset=utf-8',
      if (accessToken != null && accessToken.isNotEmpty)
        'Authorization': 'Bearer $accessToken',
    };

    http.Response response;
    try {
      final encoded = body != null ? jsonEncode(body) : null;
      switch (method) {
        case 'GET':
          response = await _httpClient.get(uri, headers: headers).timeout(_timeout);
        case 'POST':
          response = await _httpClient
              .post(uri, headers: headers, body: encoded)
              .timeout(_timeout);
        case 'DELETE':
          response = await _httpClient
              .delete(uri, headers: headers, body: encoded)
              .timeout(_timeout);
        default:
          throw UnsupportedError('Unsupported HTTP method: $method');
      }
    } on AuthException {
      rethrow;
    } on TimeoutException {
      throw const AuthException(
        code: AuthErrorCode.network,
        userMessage: '连接账号服务超时，请检查网络后重试',
      );
    } catch (_) {
      throw const AuthException(
        code: AuthErrorCode.network,
        userMessage: '无法连接账号服务，请检查网络后重试',
      );
    }

    Map<String, dynamic> decoded = const <String, dynamic>{};
    if (response.bodyBytes.isNotEmpty) {
      try {
        final raw = jsonDecode(utf8.decode(response.bodyBytes));
        if (raw is Map<String, dynamic>) {
          decoded = raw;
        }
      } catch (_) {
        // Handled below via statusCode check.
      }
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return decoded;
    }

    throw _mapApiError(response.statusCode, decoded);
  }

  static AuthException _mapApiError(
    int statusCode,
    Map<String, dynamic> decoded,
  ) {
    final errObj = decoded['error'];
    final errMap =
        errObj is Map<String, dynamic> ? errObj : const <String, dynamic>{};
    final serverCode = (errMap['code'] as String? ?? '').trim();
    final serverMessage = (errMap['message'] as String? ?? '').trim();
    final retryAfter = (errMap['retry_after_seconds'] as num?)?.toInt();
    final remaining = (errMap['remaining_attempts'] as num?)?.toInt();
    final reqId = (decoded['request_id'] as String?)?.trim();

    final mappedCode = switch (serverCode) {
      'invalid_email' => AuthErrorCode.invalidEmail,
      'recipient_not_allowed' => AuthErrorCode.recipientNotAllowed,
      'resend_cooldown' => AuthErrorCode.resendCooldown,
      'rate_limited' => AuthErrorCode.rateLimited,
      'mail_delivery_failed' => AuthErrorCode.mailDeliveryFailed,
      'invalid_code' || 'invalid_code_format' => AuthErrorCode.invalidCode,
      'code_expired' => AuthErrorCode.codeExpired,
      'code_superseded' => AuthErrorCode.codeSuperseded,
      'code_already_used' => AuthErrorCode.codeAlreadyUsed,
      'too_many_attempts' => AuthErrorCode.tooManyAttempts,
      _ => statusCode == 401
          ? AuthErrorCode.unauthorized
          : (statusCode == 429
              ? AuthErrorCode.rateLimited
              : AuthErrorCode.serverError),
    };

    final fallbackMsg = switch (mappedCode) {
      AuthErrorCode.invalidEmail => '请输入格式正确的邮箱地址',
      AuthErrorCode.recipientNotAllowed => '当前私测环境仅向已授权测试邮箱发送验证码',
      AuthErrorCode.resendCooldown => '验证码已发送，请稍后再试',
      AuthErrorCode.rateLimited => '请求过于频繁，请稍后再试',
      AuthErrorCode.mailDeliveryFailed => '验证码邮件发送失败，请稍后重试',
      AuthErrorCode.invalidCode => '验证码不正确，请核对后重试',
      AuthErrorCode.codeExpired => '验证码已过期，请重新发送',
      AuthErrorCode.codeSuperseded => '已发送新验证码，旧验证码已失效',
      AuthErrorCode.codeAlreadyUsed => '该验证码已使用，请重新获取',
      AuthErrorCode.tooManyAttempts => '错误次数过多，请重新获取验证码',
      AuthErrorCode.unauthorized => '登录状态已失效，请重新登录',
      _ => '账号服务暂时不可用，请稍后重试',
    };

    return AuthException(
      code: mappedCode,
      userMessage: serverMessage.isNotEmpty ? serverMessage : fallbackMsg,
      retryAfterSeconds: retryAfter,
      remainingAttempts: remaining,
      requestId: reqId,
    );
  }
}

final authApiClientProvider = Provider<AuthApiClient>((ref) {
  return AuthApiClient();
});
