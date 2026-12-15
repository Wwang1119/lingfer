import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../domain/auth_controller.dart';
import '../domain/auth_models.dart';
import 'six_digit_otp_field.dart';

const Key kEmailAuthAddressInputKey =
    ValueKey<String>('lingfer_email_address_input');

/// Editorial two-step email verification login bottom sheet (`Email -> 6-digit OTP`).
class EmailAuthSheet extends ConsumerStatefulWidget {
  const EmailAuthSheet({super.key});

  @override
  ConsumerState<EmailAuthSheet> createState() => _EmailAuthSheetState();
}

class _EmailAuthSheetState extends ConsumerState<EmailAuthSheet> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _otpController = TextEditingController();
  final FocusNode _emailFocus = FocusNode();
  final FocusNode _otpFocus = FocusNode();

  EmailChallengeTicket? _ticket;
  Timer? _countdownTimer;
  int _resendRemainingSeconds = 0;
  int _validityRemainingSeconds = 0;
  bool _isSubmitting = false;
  String? _errorMessage;
  bool _otpHasError = false;

  bool get _isVerifyStep => _ticket != null;

  @override
  void initState() {
    super.initState();
    _emailFocus.addListener(_onEmailFocusChanged);
    _emailController.addListener(_onEmailTextChanged);
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _emailFocus.removeListener(_onEmailFocusChanged);
    _emailController.removeListener(_onEmailTextChanged);
    _emailController.dispose();
    _otpController.dispose();
    _emailFocus.dispose();
    _otpFocus.dispose();
    super.dispose();
  }

  void _onEmailFocusChanged() {
    if (mounted) setState(() {});
  }

  void _onEmailTextChanged() {
    if (mounted) setState(() {});
  }

  void _startTimers({
    required int resendSeconds,
    required int validitySeconds,
  }) {
    _countdownTimer?.cancel();
    setState(() {
      _resendRemainingSeconds = resendSeconds.clamp(0, 3600);
      _validityRemainingSeconds = validitySeconds.clamp(0, 7200);
    });
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final nextResend =
          _resendRemainingSeconds > 0 ? _resendRemainingSeconds - 1 : 0;
      final nextValidity =
          _validityRemainingSeconds > 0 ? _validityRemainingSeconds - 1 : 0;
      setState(() {
        _resendRemainingSeconds = nextResend;
        _validityRemainingSeconds = nextValidity;
      });
      if (nextResend == 0 && nextValidity == 0) {
        timer.cancel();
      }
    });
  }

  Future<void> _handleSendCode({bool isResend = false}) async {
    if (_isSubmitting) return;
    final email = (_isVerifyStep && isResend)
        ? _ticket!.email
        : _emailController.text.trim();
    if (!isPlausibleEmail(email)) {
      setState(() {
        _errorMessage = '请输入格式正确的邮箱地址';
      });
      return;
    }

    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
      _otpHasError = false;
    });

    try {
      final ticket =
          await ref.read(authControllerProvider.notifier).requestChallenge(email);
      if (!mounted) return;
      _otpController.clear();
      setState(() {
        _ticket = ticket;
        _isSubmitting = false;
        _errorMessage = null;
        _otpHasError = false;
      });
      _startTimers(
        resendSeconds: ticket.resendAfterSeconds,
        validitySeconds: ticket.expiresInSeconds,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _otpFocus.requestFocus();
        }
      });
    } on AuthException catch (err) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = err.userMessage;
        if (err.retryAfterSeconds != null && err.retryAfterSeconds! > 0) {
          _resendRemainingSeconds = err.retryAfterSeconds!;
        }
      });
      if (err.retryAfterSeconds != null &&
          err.retryAfterSeconds! > 0 &&
          _isVerifyStep) {
        _startTimers(
          resendSeconds: err.retryAfterSeconds!,
          validitySeconds: _validityRemainingSeconds,
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = '无法连接账号服务，请检查网络后重试';
      });
    }
  }

  Future<void> _handleVerify([String? submittedCode]) async {
    if (_isSubmitting || _ticket == null) return;
    final code = (submittedCode ?? _otpController.text).trim();
    if (code.length != 6) return;

    FocusManager.instance.primaryFocus?.unfocus();
    if (_validityRemainingSeconds <= 0) {
      setState(() {
        _otpHasError = true;
        _errorMessage = LingferStrings.codeExpiredInlineHint;
      });
      return;
    }

    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
      _otpHasError = false;
    });

    try {
      await ref.read(authControllerProvider.notifier).verifyAndSignIn(
            email: _ticket!.email,
            code: code,
            challengeId: _ticket!.challengeId,
          );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on AuthException catch (err) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _otpHasError = true;
        _errorMessage = err.userMessage;
        if (err.code == AuthErrorCode.codeExpired) {
          _validityRemainingSeconds = 0;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _otpHasError = true;
        _errorMessage = '无法连接账号服务，请检查网络后重试';
      });
    }
  }

  void _backToEmailStep() {
    _countdownTimer?.cancel();
    _otpController.clear();
    setState(() {
      _ticket = null;
      _errorMessage = null;
      _otpHasError = false;
      _resendRemainingSeconds = 0;
      _validityRemainingSeconds = 0;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _emailFocus.requestFocus();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);

    return LingferBottomSheetShell(
      title: _isVerifyStep
          ? LingferStrings.verifyCodeSheetTitle
          : LingferStrings.emailLoginSheetTitle,
      maxHeightFactor: 0.86,
      trailing: _isVerifyStep
          ? CupertinoButton(
              padding: EdgeInsets.zero,
              minimumSize: const Size(48, 36),
              onPressed: _isSubmitting ? null : _backToEmailStep,
              child: Text(
                LingferStrings.changeEmailAction,
                style: TextStyle(
                  color: palette.brand,
                  fontSize: LingferTokens.fontSizeCaption,
                  fontWeight: FontWeight.w600,
                ),
              ),
            )
          : null,
      child: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        child: AnimatedSwitcher(
          duration: LingferTokens.animationDuration,
          switchInCurve: LingferTokens.animationCurve,
          child: _isVerifyStep
              ? _buildVerifyStep(palette)
              : _buildEmailStep(palette),
        ),
      ),
    );
  }

  Widget _buildEmailStep(LingferPalette palette) {
    final hasText = _emailController.text.trim().isNotEmpty;
    final canSubmit = isPlausibleEmail(_emailController.text) && !_isSubmitting;

    return Column(
      key: const ValueKey<String>('auth_step_email'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          LingferStrings.emailLoginSheetIntro,
          style: TextStyle(
            color: palette.inkSecondary,
            fontSize: LingferTokens.fontSizeCaption,
            height: 1.5,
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
              color: _emailFocus.hasFocus ? palette.brand : palette.divider,
              width: _emailFocus.hasFocus ? 1.4 : 1.0,
            ),
          ),
          child: Row(
            children: <Widget>[
              Icon(
                CupertinoIcons.mail,
                size: 18,
                color:
                    _emailFocus.hasFocus ? palette.brand : palette.inkSecondary,
              ),
              const SizedBox(width: LingferTokens.space8),
              Expanded(
                child: CupertinoTextField.borderless(
                  key: kEmailAuthAddressInputKey,
                  controller: _emailController,
                  focusNode: _emailFocus,
                  enabled: !_isSubmitting,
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
                  onChanged: (_) {
                    if (_errorMessage != null) {
                      setState(() => _errorMessage = null);
                    }
                  },
                  onSubmitted: (_) {
                    if (canSubmit) _handleSendCode();
                  },
                ),
              ),
              if (hasText && !_isSubmitting)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    _emailController.clear();
                    setState(() => _errorMessage = null);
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
        const SizedBox(height: LingferTokens.space12),
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: LingferTokens.space12,
            vertical: 10,
          ),
          decoration: BoxDecoration(
            color: palette.surface.withValues(alpha: 0.65),
            borderRadius: BorderRadius.circular(LingferTokens.space12),
            border: Border.all(color: palette.divider),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(
                  CupertinoIcons.device_phone_portrait,
                  size: 15,
                  color: palette.inkSecondary,
                ),
              ),
              const SizedBox(width: LingferTokens.space8),
              Expanded(
                child: Text(
                  LingferStrings.emailLocalDataReassurance,
                  style: TextStyle(
                    color: palette.inkSecondary,
                    fontSize: LingferTokens.fontSizeCaption,
                    height: 1.45,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_errorMessage != null) ...<Widget>[
          const SizedBox(height: LingferTokens.space12),
          _InlineFeedbackBanner(
            message: _errorMessage!,
            palette: palette,
          ),
        ],
        const SizedBox(height: LingferTokens.space24),
        LingferPrimaryButton(
          label: LingferStrings.sendSixDigitCode,
          isLoading: _isSubmitting,
          onPressed: canSubmit ? () => _handleSendCode() : null,
        ),
      ],
    );
  }

  Widget _buildVerifyStep(LingferPalette palette) {
    final ticket = _ticket!;
    final isExpired = _validityRemainingSeconds <= 0;
    final canVerify =
        _otpController.text.trim().length == 6 && !_isSubmitting && !isExpired;
    final canResend = _resendRemainingSeconds == 0 && !_isSubmitting;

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
          controller: _otpController,
          focusNode: _otpFocus,
          enabled: !_isSubmitting,
          hasError: _otpHasError || isExpired,
          onChanged: (_) {
            if (_errorMessage != null || _otpHasError) {
              setState(() {
                _errorMessage = null;
                _otpHasError = false;
              });
            }
          },
          onCompleted: (code) => _handleVerify(code),
        ),
        const SizedBox(height: LingferTokens.space12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Flexible(
              child: Text(
                isExpired
                    ? LingferStrings.codeExpiredInlineHint
                    : LingferStrings.codeValidityTenMinutes,
                style: TextStyle(
                  color: isExpired ? palette.danger : palette.inkSecondary,
                  fontSize: LingferTokens.fontSizeCaption,
                ),
              ),
            ),
            const SizedBox(width: LingferTokens.space8),
            if (!canResend)
              Text(
                LingferStrings.resendCountdownLabel(_resendRemainingSeconds),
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
                onTap: () => _handleSendCode(isResend: true),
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
        if (_errorMessage != null) ...<Widget>[
          const SizedBox(height: LingferTokens.space12),
          _InlineFeedbackBanner(
            message: _errorMessage!,
            palette: palette,
          ),
        ],
        const SizedBox(height: LingferTokens.space24),
        LingferPrimaryButton(
          label: LingferStrings.verifyAndSignIn,
          isLoading: _isSubmitting,
          onPressed: canVerify ? () => _handleVerify() : null,
        ),
      ],
    );
  }
}

class _InlineFeedbackBanner extends StatelessWidget {
  const _InlineFeedbackBanner({
    required this.message,
    required this.palette,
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
