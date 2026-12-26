import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/auth_api_client.dart';
import '../domain/auth_controller.dart';
import '../domain/email_code_window.dart';
import '../domain/auth_models.dart';
import 'email_auth_steps.dart';

export 'email_auth_steps.dart' show kEmailAuthAddressInputKey;

/// Editorial two-step email verification login bottom sheet (`Email -> 6-digit OTP`).
class EmailAuthSheet extends ConsumerStatefulWidget {
  const EmailAuthSheet({super.key});

  @override
  ConsumerState<EmailAuthSheet> createState() => _EmailAuthSheetState();
}

class _EmailAuthSheetState extends ConsumerState<EmailAuthSheet>
    with WidgetsBindingObserver {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _otpController = TextEditingController();
  final FocusNode _emailFocus = FocusNode();
  final FocusNode _otpFocus = FocusNode();

  EmailChallengeTicket? _ticket;
  Timer? _countdownTimer;
  late final EmailCodeWindow _window;
  var _time = (resend: 0, validity: 0, verify: 0);
  bool _isSubmitting = false;
  String? _errorMessage;
  bool _otpHasError = false;

  bool get _isVerifyStep => _ticket != null;

  @override
  void initState() {
    super.initState();
    _window = EmailCodeWindow(ref.read(authApiClientProvider).localTime);
    WidgetsBinding.instance.addObserver(this);
    _emailFocus.addListener(_onFieldUpdated);
    _emailController.addListener(_onFieldUpdated);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopTimer();
    _emailFocus.removeListener(_onFieldUpdated);
    _emailController.removeListener(_onFieldUpdated);
    _emailController.dispose();
    _otpController.dispose();
    _emailFocus.dispose();
    _otpFocus.dispose();
    super.dispose();
  }

  void _onFieldUpdated() {
    if (mounted) _refreshTime(force: true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshTime();
    } else if (state != AppLifecycleState.inactive) {
      _stopTimer();
    }
  }

  void _stopTimer() {
    _countdownTimer?.cancel();
    _countdownTimer = null;
  }

  void _refreshTime({bool force = false}) {
    final next = _window.remaining(_ticket?.email ?? _emailController.text);
    if (force || _time != next) setState(() => _time = next);
    if (next.resend == 0 && next.validity == 0 && next.verify == 0) {
      _stopTimer();
    } else if (WidgetsBinding.instance.lifecycleState !=
            AppLifecycleState.paused &&
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.hidden) {
      _countdownTimer ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) _refreshTime();
      });
    }
  }

  Future<void> _handleSendCode({bool isResend = false}) async {
    if (_isSubmitting) return;
    final email = (_isVerifyStep && isResend)
        ? _ticket!.email
        : _emailController.text.trim();
    _refreshTime();
    if (_time.resend > 0) return;
    if (!isPlausibleEmail(email)) {
      setState(() => _errorMessage = LingferAuthStrings.invalidAddress);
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
      _window.issue(ticket);
      _refreshTime();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _isVerifyStep && _time.validity > 0) {
          _otpFocus.requestFocus();
        }
      });
    } on AuthException catch (err) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = err.userMessage;
      });
      final retry = err.retryAfterSeconds ?? 0;
      if (retry > 0) _window.waitToSend(email, retry);
      _refreshTime();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = LingferAuthStrings.unavailable;
      });
    }
  }

  Future<void> _handleVerify([String? submittedCode]) async {
    if (_isSubmitting || _ticket == null) return;
    final code = (submittedCode ?? _otpController.text).trim();
    if (code.length != 6) return;

    FocusManager.instance.primaryFocus?.unfocus();
    _refreshTime();
    if (_time.verify > 0) return;
    if (_time.validity <= 0) {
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
      await ref
          .read(authControllerProvider.notifier)
          .verifyAndSignIn(
            email: _ticket!.email,
            code: code,
            challengeId: _ticket!.challengeId,
          );
      if (!mounted) return;
      if (ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop(true);
      }
    } on AuthException catch (err) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _otpHasError = true;
        _errorMessage = err.userMessage;
      });
      _window.verificationFailed(err);
      _refreshTime();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _otpHasError = true;
        _errorMessage = LingferAuthStrings.unavailable;
      });
    }
  }

  void _backToEmailStep() {
    _stopTimer();
    _window.changeAddress();
    _otpController.clear();
    setState(() {
      _ticket = null;
      _errorMessage = null;
      _otpHasError = false;
      _time = _window.remaining(_emailController.text);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _refreshTime();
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
      maxHeightFactor: 0.88,
      trailing: _isVerifyStep
          ? CupertinoButton(
              padding: EdgeInsets.zero,
              minimumSize: const Size.square(LingferTokens.minTouchTarget),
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
        primary: false,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        child: AnimatedSwitcher(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : LingferTokens.animationDuration,
          switchInCurve: LingferTokens.animationCurve,
          child: _isVerifyStep
              ? EmailAuthVerifyStep(
                  ticket: _ticket!,
                  controller: _otpController,
                  focusNode: _otpFocus,
                  palette: palette,
                  isSubmitting: _isSubmitting,
                  otpHasError: _otpHasError,
                  resendRemainingSeconds: _time.resend,
                  validityRemainingSeconds: _time.validity,
                  verifyRemainingSeconds: _time.verify,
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
                  resendRemainingSeconds: _time.resend,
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
