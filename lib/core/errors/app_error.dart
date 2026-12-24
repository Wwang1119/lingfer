/// Typed domain errors used across importer, lexicon, and AI services.
enum LingferErrorKind {
  corruptedFile,
  unsupportedFormat,
  unconfiguredAi,
  missingContextSentence,
  offline,
  timeout,
  unauthorized,
  rateLimited,
  budgetExceeded,
  protocolMismatch,
  upstreamFailure,
  ocrUnavailable,
  unknown;

  /// Whether a failed AI request is transient and should offer a 1-tap Retry CTA (`AI1`).
  bool get isRecoverableAiError => switch (this) {
        LingferErrorKind.offline ||
        LingferErrorKind.timeout ||
        LingferErrorKind.rateLimited ||
        LingferErrorKind.budgetExceeded ||
        LingferErrorKind.upstreamFailure ||
        LingferErrorKind.unknown =>
          true,
        _ => false,
      };
}

class LingferError implements Exception {
  const LingferError({
    required this.kind,
    required this.userMessage,
    this.cause,
  });

  final LingferErrorKind kind;
  final String userMessage;
  final Object? cause;

  @override
  String toString() => 'LingferError($kind): $userMessage';
}
