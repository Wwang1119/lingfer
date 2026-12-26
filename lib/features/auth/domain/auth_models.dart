import 'package:flutter/foundation.dart';

enum AuthErrorCode {
  unconfigured,
  network,
  invalidEmail,
  recipientNotAllowed,
  resendCooldown,
  rateLimited,
  mailDeliveryFailed,
  invalidCode,
  codeExpired,
  codeSuperseded,
  codeAlreadyUsed,
  tooManyAttempts,
  unauthorized,
  serverError,
}

@immutable
class AuthException implements Exception {
  const AuthException({
    required this.code,
    required this.userMessage,
    this.retryAfterSeconds,
    this.remainingAttempts,
    this.requestId,
  });

  final AuthErrorCode code;
  final String userMessage;
  final int? retryAfterSeconds;
  final int? remainingAttempts;
  final String? requestId;

  bool get isUnauthorized => code == AuthErrorCode.unauthorized;

  @override
  String toString() => 'AuthException($code): $userMessage';
}

@immutable
class AuthUser {
  const AuthUser({
    required this.id,
    required this.maskedEmail,
    required this.status,
    required this.planTier,
    required this.createdAtEpochSeconds,
    this.lastLoginAtEpochSeconds,
    this.isNewUser = false,
  });

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    return AuthUser(
      id: (json['id'] as String? ?? '').trim(),
      maskedEmail: (json['masked_email'] as String? ?? '').trim(),
      status: (json['status'] as String? ?? 'active').trim(),
      planTier: (json['plan_tier'] as String? ?? 'free').trim(),
      createdAtEpochSeconds: (json['created_at'] as num?)?.toInt() ?? 0,
      lastLoginAtEpochSeconds: (json['last_login_at'] as num?)?.toInt(),
      isNewUser: json['is_new_user'] == true,
    );
  }

  final String id;
  final String maskedEmail;
  final String status;
  final String planTier;
  final int createdAtEpochSeconds;
  final int? lastLoginAtEpochSeconds;
  final bool isNewUser;

  bool get isActive => status == 'active';

  String get monogram {
    final trimmed = maskedEmail.trim();
    if (trimmed.isEmpty) return '语';
    final first = trimmed[0].toUpperCase();
    return RegExp(r'[A-Z0-9]').hasMatch(first) ? first : '语';
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'masked_email': maskedEmail,
    'status': status,
    'plan_tier': planTier,
    'created_at': createdAtEpochSeconds,
    if (lastLoginAtEpochSeconds != null)
      'last_login_at': lastLoginAtEpochSeconds,
    'is_new_user': isNewUser,
  };
}

@immutable
class AuthSession {
  const AuthSession({
    required this.sessionId,
    required this.accessToken,
    required this.refreshToken,
    required this.accessExpiresAtEpochSeconds,
    required this.refreshExpiresAtEpochSeconds,
  });

  factory AuthSession.fromJson(Map<String, dynamic> json) {
    return AuthSession(
      sessionId: (json['session_id'] as String? ?? '').trim(),
      accessToken: (json['access_token'] as String? ?? '').trim(),
      refreshToken: (json['refresh_token'] as String? ?? '').trim(),
      accessExpiresAtEpochSeconds:
          (json['access_expires_at'] as num?)?.toInt() ?? 0,
      refreshExpiresAtEpochSeconds:
          (json['refresh_expires_at'] as num?)?.toInt() ?? 0,
    );
  }

  final String sessionId;
  final String accessToken;
  final String refreshToken;
  final int accessExpiresAtEpochSeconds;
  final int refreshExpiresAtEpochSeconds;

  bool isAccessExpired(DateTime now, {int skewSeconds = 45}) {
    final nowSec = now.millisecondsSinceEpoch ~/ 1000;
    return nowSec + skewSeconds >= accessExpiresAtEpochSeconds;
  }

  bool isRefreshExpired(DateTime now) {
    final nowSec = now.millisecondsSinceEpoch ~/ 1000;
    return nowSec >= refreshExpiresAtEpochSeconds;
  }

  AuthSession copyWithMeta({
    required int accessExpiresAtEpochSeconds,
    required int refreshExpiresAtEpochSeconds,
  }) {
    return AuthSession(
      sessionId: sessionId,
      accessToken: accessToken,
      refreshToken: refreshToken,
      accessExpiresAtEpochSeconds: accessExpiresAtEpochSeconds,
      refreshExpiresAtEpochSeconds: refreshExpiresAtEpochSeconds,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'session_id': sessionId,
    'access_token': accessToken,
    'refresh_token': refreshToken,
    'access_expires_at': accessExpiresAtEpochSeconds,
    'refresh_expires_at': refreshExpiresAtEpochSeconds,
  };
}

@immutable
class StoredAuthSnapshot {
  const StoredAuthSnapshot({required this.user, required this.session});

  factory StoredAuthSnapshot.fromJson(Map<String, dynamic> json) {
    final userMap = json['user'];
    final sessionMap = json['session'];
    if (userMap is! Map<String, dynamic> ||
        sessionMap is! Map<String, dynamic>) {
      throw const FormatException('Invalid auth snapshot structure');
    }
    final user = AuthUser.fromJson(userMap);
    final session = AuthSession.fromJson(sessionMap);
    if (user.id.isEmpty ||
        !user.isActive ||
        session.sessionId.isEmpty ||
        session.accessExpiresAtEpochSeconds <= 0 ||
        session.refreshExpiresAtEpochSeconds <= 0 ||
        session.accessToken.isEmpty ||
        session.refreshToken.isEmpty) {
      throw const FormatException('Incomplete auth snapshot');
    }
    return StoredAuthSnapshot(user: user, session: session);
  }

  final AuthUser user;
  final AuthSession session;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'user': user.toJson(),
    'session': session.toJson(),
  };
}

@immutable
class EmailChallengeTicket {
  const EmailChallengeTicket({
    required this.challengeId,
    required this.email,
    required this.maskedEmail,
    required this.expiresInSeconds,
    required this.resendAfterSeconds,
    required this.issuedAt,
  });

  final String challengeId;
  final String email;
  final String maskedEmail;
  final int expiresInSeconds;
  final int resendAfterSeconds;
  final DateTime issuedAt;
}

bool isPlausibleEmail(String raw) {
  final trimmed = raw.trim();
  if (trimmed.length < 5 || trimmed.length > 254 || trimmed.contains('..')) {
    return false;
  }
  final at = trimmed.indexOf('@');
  if (at <= 0 || at != trimmed.lastIndexOf('@') || at >= trimmed.length - 3) {
    return false;
  }
  final domain = trimmed.substring(at + 1);
  if (!domain.contains('.') || domain.startsWith('.') || domain.endsWith('.')) {
    return false;
  }
  return RegExp(r"^[^\s@]+@[^\s@]+\.[^\s@]{2,}$").hasMatch(trimmed);
}
