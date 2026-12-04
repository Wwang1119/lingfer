/// Typed domain errors used across importer, lexicon, and AI services.
enum LingferErrorKind {
  corruptedFile,
  unsupportedFormat,
  unconfiguredAi,
  offline,
  unauthorized,
  rateLimited,
  budgetExceeded,
  upstreamFailure,
  ocrUnavailable,
  unknown,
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
