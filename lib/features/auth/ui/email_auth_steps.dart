import 'package:flutter/cupertino.dart';

import '../../../app/strings.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../domain/auth_models.dart';
import 'six_digit_otp_field.dart';

const Key kEmailAuthAddressInputKey =
    ValueKey<String>('lingfer_email_address_input');

class EmailAuthEntryStep extends StatelessWidget {
  const EmailAuthEntryStep({
    required this.controller,
    required this.focusNode,
    required this.palette,
    required this.isSubmitting,
    required this.errorMessage,
    required this.onClearError,
    required this.onSubmit,
    super.key,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final LingferPalette palette;
  final bool isSubmitting;
  final String? errorMessage;
  final VoidCallback onClearError;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final hasText = controller.text.trim().isNotEmpty;
    final canSubmit = isPlausibleEmail(controller.text) && !isSubmitting;

    return Column(
      key: const ValueKey<String>('auth_step_email'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          '${LingferStrings.emailLoginSheetIntro} · ${LingferStrings.emailLocalDataReassurance}',
          key: const Key('email_auth_consequence_copy'),
          style: TextStyle(
            color: palette.inkSecondary,
            fontSize: LingferTokens.fontSizeCaption,
            height: 1.45,
          ),
        ),
        const SizedBox(height: LingferTokens.space16),
        AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: LingferTokens.animationCurve,
          padding: const EdgeInsets.symmetric(
            horizontal: LingferTokens.space12,
            vertical: LingferTokens.space4,
          ),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: focusNode.hasFocus ? palette.brand : palette.divider,
              width: focusNode.hasFocus ? 1.4 : 1.0,
            ),
          ),
          child: Row(
            children: <Widget>[
              Icon(
                CupertinoIcons.mail,
                size: 18,
                color:
                    focusNode.hasFocus ? palette.brand : palette.inkSecondary,
              ),
              const SizedBox(width: LingferTokens.space8),
              Expanded(
                child: CupertinoTextField.borderless(
                  key: kEmailAuthAddressInputKey,
                  controller: controller,
                  focusNode: focusNode,
                  enabled: !isSubmitting,
                  placeholder: LingferStrings.emailInputPlaceholder,
                  placeholderStyle: TextStyle(
                    color: palette.inkSecondary.withValues(alpha: 0.7),
                    fontSize: LingferTokens.fontSizeBody - 1,
                  ),
                  style: TextStyle(
                    color: palette.ink,
                    fontSize: LingferTokens.fontSizeBody - 1,
                  ),
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.send,
                  autofillHints: const <String>[AutofillHints.email],
                  autocorrect: false,
                  padding: const EdgeInsets.symmetric(
                    vertical: LingferTokens.space12,
                  ),
                  onChanged: (_) => onClearError(),
                  onSubmitted: (_) {
                    if (canSubmit) onSubmit();
                  },
                ),
              ),
              if (hasText && !isSubmitting)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    controller.clear();
                    onClearError();
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(LingferTokens.space4),
                    child: Icon(
                      CupertinoIcons.clear_circled_solid,
                      size: 17,
                      color: palette.inkSecondary.withValues(alpha: 0.6),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (errorMessage != null) ...<Widget>[
          const SizedBox(height: LingferTokens.space12),
          EmailAuthFeedbackBanner(message: errorMessage!, palette: palette),
        ],
        const SizedBox(height: LingferTokens.space16),
        LingferPrimaryButton(
          label: LingferStrings.sendSixDigitCode,
          isLoading: isSubmitting,
          onPressed: canSubmit ? onSubmit : null,
        ),
      ],
    );
  }
}

class EmailAuthVerifyStep extends StatelessWidget {
  const EmailAuthVerifyStep({
    required this.ticket,
    required this.controller,
    required this.focusNode,
    required this.palette,
    required this.isSubmitting,
    required this.otpHasError,
    required this.resendRemainingSeconds,
    required this.validityRemainingSeconds,
    required this.errorMessage,
    required this.onOtpChanged,
    required this.onCompleted,
    required this.onResend,
    required this.onVerifyTap,
    super.key,
  });

  final EmailChallengeTicket ticket;
  final TextEditingController controller;
  final FocusNode focusNode;
  final LingferPalette palette;
  final bool isSubmitting;
  final bool otpHasError;
  final int resendRemainingSeconds;
  final int validityRemainingSeconds;
  final String? errorMessage;
  final VoidCallback onOtpChanged;
  final ValueChanged<String> onCompleted;
  final VoidCallback onResend;
  final VoidCallback onVerifyTap;

  @override
  Widget build(BuildContext context) {
    final isExpired = validityRemainingSeconds <= 0;
    final canVerify =
        controller.text.trim().length == 6 && !isSubmitting && !isExpired;
    final canResend = resendRemainingSeconds == 0 && !isSubmitting;

    return Column(
      key: const ValueKey<String>('auth_step_verify'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          LingferStrings.codeSentToMaskedEmail(ticket.maskedEmail),
          style: TextStyle(
            color: palette.inkSecondary,
            fontSize: LingferTokens.fontSizeCaption,
            height: 1.5,
          ),
        ),
        const SizedBox(height: LingferTokens.space16),
        SixDigitOtpField(
          controller: controller,
          focusNode: focusNode,
          enabled: !isSubmitting,
          hasError: otpHasError || isExpired,
          onChanged: (_) => onOtpChanged(),
          onCompleted: onCompleted,
        ),
        const SizedBox(height: LingferTokens.space12),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: LingferTokens.space8,
          runSpacing: LingferTokens.space4,
          children: <Widget>[
            Text(
              isExpired
                  ? LingferStrings.codeExpiredInlineHint
                  : LingferStrings.codeValidityTenMinutes,
              style: TextStyle(
                color: isExpired ? palette.danger : palette.inkSecondary,
                fontSize: LingferTokens.fontSizeCaption,
              ),
            ),
            if (!canResend)
              Text(
                LingferStrings.resendCountdownLabel(resendRemainingSeconds),
                style: TextStyle(
                  color: palette.inkSecondary,
                  fontSize: LingferTokens.fontSizeCaption,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              )
            else
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onResend,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: LingferTokens.space4,
                  ),
                  child: Text(
                    LingferStrings.resendVerificationCode,
                    style: TextStyle(
                      color: palette.brand,
                      fontSize: LingferTokens.fontSizeCaption,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (errorMessage != null) ...<Widget>[
          const SizedBox(height: LingferTokens.space12),
          EmailAuthFeedbackBanner(message: errorMessage!, palette: palette),
        ],
        const SizedBox(height: LingferTokens.space16),
        LingferPrimaryButton(
          label: LingferStrings.verifyAndSignIn,
          isLoading: isSubmitting,
          onPressed: canVerify ? onVerifyTap : null,
        ),
      ],
    );
  }
}

class EmailAuthFeedbackBanner extends StatelessWidget {
  const EmailAuthFeedbackBanner({
    required this.message,
    required this.palette,
    super.key,
  });

  final String message;
  final LingferPalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: LingferTokens.space12,
        vertical: 10,
      ),
      decoration: BoxDecoration(
        color: LingferTokens.dangerTint,
        borderRadius: BorderRadius.circular(LingferTokens.space12),
        border: Border.all(
          color: palette.danger.withValues(alpha: 0.28),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(
              CupertinoIcons.exclamationmark_circle,
              size: 16,
              color: palette.danger,
            ),
          ),
          const SizedBox(width: LingferTokens.space8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: palette.danger,
                fontSize: LingferTokens.fontSizeCaption,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
