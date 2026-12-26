import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/ai_status_strings.dart';
import '../../../app/strings.dart';
import '../../../core/ai/ai_client.dart';
import '../../../core/errors/app_error.dart';

typedef PassageLoad<T> =
    Stream<ComprehensionStreamSnapshot<T>> Function(
      AiCancellation cancellation,
    );

/// One tab and lens pair. A failure stays visible until the reader retries.
/// While in flight, [value] is a preview. Only a terminal result survives
/// cancellation, interruption or a change of lens.
final class PassageRun<T extends Object> {
  PassageRun({required this.fallback, required this.onChanged});

  final String fallback;
  final VoidCallback onChanged;
  AiCancellation? _request;
  StreamSubscription<ComprehensionStreamSnapshot<T>>? _subscription;
  LingferError? _error;
  T? _value;

  T? get value => _value;
  LingferError? get error => _error;
  bool get loading => _request != null;
  bool get awaitingConsent => _error?.kind == LingferErrorKind.unconfiguredAi;

  void start(PassageLoad<T> load, {bool retry = false}) {
    if (loading || (_error != null && !retry) || _value != null) return;
    final request = _request = AiCancellation();
    _error = null;
    onChanged();
    try {
      _subscription = load(request).listen(
        (snap) {
          if (_request != request) return;
          _value = snap.value;
          if (snap.isDone) _request = null;
          onChanged();
        },
        onError: (Object error) => _fail(request, error),
        onDone: () => _fail(
          request,
          const LingferError(
            kind: LingferErrorKind.upstreamFailure,
            userMessage: LingferAiStatusStrings.streamInterrupted,
          ),
        ),
        cancelOnError: true,
      );
    } catch (error) {
      _fail(request, error);
    }
  }

  void _fail(AiCancellation request, Object cause) {
    if (_request != request) return;
    _request = null;
    _subscription = null;
    _value = null;
    _error = cause is LingferError
        ? cause
        : LingferError(kind: LingferErrorKind.unknown, userMessage: fallback);
    onChanged();
  }

  void stop() {
    if (!loading) return;
    detach();
    _error = const LingferError(
      kind: LingferErrorKind.upstreamFailure,
      userMessage: LingferPassageStrings.stopped,
    );
    onChanged();
  }

  /// Called for a style change or dismissal. Drop the request identity
  /// before cancelling so late frames cannot overwrite the next attempt.
  void detach() {
    final request = _request;
    if (request != null) {
      _request = null;
      _value = null;
      request.cancel();
    }
    unawaited(_unsubscribe(_subscription));
    _subscription = null;
  }

  Future<void> _unsubscribe(StreamSubscription<Object?>? sub) async {
    try {
      await sub?.cancel();
    } catch (_) {
      // Disposal may surface a deferred transport error from an old stream.
    }
  }
}
