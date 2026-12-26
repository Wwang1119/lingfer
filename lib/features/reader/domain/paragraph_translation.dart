import '../../../app/ai_status_strings.dart';
import '../../../core/errors/app_error.dart';

class ParagraphTxState {
  const ParagraphTxState({
    this.isLoading = false,
    this.text,
    this.error,
    this.canRetry = true,
  });

  // Each pending translation has a unique identity. A manual retry must
  // invalidate an old result regardless of which HTTP response wins.
  ParagraphTxState.loading()
    : isLoading = true,
      text = null,
      error = null,
      canRetry = false;

  factory ParagraphTxState.failure(LingferError error) => ParagraphTxState(
    error: error.userMessage,
    canRetry: error.kind.isRecoverableAiError,
  );
  final bool isLoading;
  final String? text;
  final String? error;
  final bool canRetry;
  bool get requiresConsent => error == LingferAiStatusStrings.aliyunConsentOff;
}
