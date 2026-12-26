import 'auth_models.dart';

/// The server is authoritative for validity and throttling. Timers only
/// prompt a repaint. Sleeping, switching to Mail or receiving a slow response
/// must never add time to an existing challenge.
class EmailCodeWindow {
  EmailCodeWindow(this._clock);
  final DateTime Function() _clock;
  final Map<String, DateTime> _resends = {};
  DateTime? _expires;
  DateTime? _verify;
  DateTime? _last;

  DateTime _now() {
    final time = _clock();
    final previous = _last;
    if (previous != null && previous.isAfter(time)) return previous;
    _last = time;
    return time;
  }

  static int _left(DateTime? until, DateTime now) {
    if (until == null || !until.isAfter(now)) return 0;
    return (until.difference(now).inMicroseconds + 999999) ~/ 1000000;
  }

  void issue(EmailChallengeTicket ticket) {
    _verify = null;
    _expires = ticket.issuedAt.add(Duration(seconds: ticket.expiresInSeconds));
    _resends[ticket.email] = ticket.issuedAt.add(
      Duration(seconds: ticket.resendAfterSeconds),
    );
  }

  void waitToSend(String email, int seconds) {
    _resends[email.trim().toLowerCase()] = _now().add(
      Duration(seconds: seconds),
    );
  }

  void verificationFailed(AuthException error) {
    if (error.code == AuthErrorCode.codeExpired ||
        error.code == AuthErrorCode.tooManyAttempts ||
        error.code == AuthErrorCode.codeAlreadyUsed ||
        error.remainingAttempts == 0 ||
        (error.code == AuthErrorCode.codeSuperseded &&
            error.remainingAttempts == null)) {
      _expires = null;
    }
    final seconds = error.retryAfterSeconds ?? 0;
    if (seconds > 0) _verify = _now().add(Duration(seconds: seconds));
  }

  ({int resend, int validity, int verify}) remaining(String email) {
    final now = _now();
    _resends.removeWhere((_, deadline) => !deadline.isAfter(now));
    return (
      resend: _left(_resends[email.trim().toLowerCase()], now),
      validity: _left(_expires, now),
      verify: _left(_verify, now),
    );
  }

  void changeAddress() {
    _verify = null;
    _expires = null;
  }
}
