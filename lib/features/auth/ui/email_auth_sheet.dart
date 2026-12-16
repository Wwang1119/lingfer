import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../domain/auth_controller.dart';
import '../domain/auth_models.dart';
import 'email_auth_steps.dart';

export 'email_auth_steps.dart' show kEmailAuthAddressInputKey;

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
    _emailFocus.addListener(_onFieldUpdated);
    _emailController.addListener(_onFieldUpdated);
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _emailFocus.removeListener(_onFieldUpdated);
    _emailController.removeListener(_onFieldUpdated);
    _emailController.dispose();
    _otpController.dispose();
    _emailFocus.dispose();
    _otpFocus.dispose();
    super.dispose();
  }

  void _onFieldUpdated() {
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
      setState(() => _errorMessage = '请输入格式正确的邮箱地址');
      return;
    }

    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
      _otpHasError = false;
    });

    try {
      final ticket = await ref
          .read(authControllerProvider.notifier)
          .requestChallenge(email);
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
        if (mounted) _otpFocus.requestFocus();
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
      if (mounted) _emailFocus.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);

    return LingferBottomSheetShell(
      title: _isVerifyStep
          ? LingferStrings.verifyCodeSheetTitle
          : LingferStrings.emailLoginSheetTitle,
      maxHeightFactor: 0.88,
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
              ? EmailAuthVerifyStep(
                  ticket: _ticket!,
                  controller: _otpController,
                  focusNode: _otpFocus,
                  palette: palette,
                  isSubmitting: _isSubmitting,
                  otpHasError: _otpHasError,
                  resendRemainingSeconds: _resendRemainingSeconds,
                  validityRemainingSeconds: _validityRemainingSeconds,
                  errorMessage: _errorMessage,
                  onOtpChanged: () {
                    if (_errorMessage != null || _otpHasError) {
                      setState(() {
                        _errorMessage = null;
                        _otpHasError = false;
                      });
                    }
                  },
                  onCompleted: (code) => _handleVerify(code),
                  onResend: () => _handleSendCode(isResend: true),
                  onVerifyTap: _handleVerify,
                )
              : EmailAuthEntryStep(
                  controller: _emailController,
                  focusNode: _emailFocus,
                  palette: palette,
                  isSubmitting: _isSubmitting,
                  errorMessage: _errorMessage,
                  onClearError: () {
                    if (_errorMessage != null) {
                      setState(() => _errorMessage = null);
                    }
                  },
                  onSubmit: _handleSendCode,
                ),
        ),
      ),
    );
  }
}
