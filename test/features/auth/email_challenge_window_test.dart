import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/features/auth/data/auth_api_client.dart';
import 'package:lingfer/features/auth/data/auth_session_store.dart';
import 'package:lingfer/features/auth/domain/auth_models.dart';
import 'package:lingfer/features/auth/domain/email_code_window.dart';
import 'package:lingfer/features/auth/ui/email_auth_sheet.dart';
import 'package:lingfer/features/auth/ui/six_digit_otp_field.dart';
import 'package:lingfer/shared/widgets/primary_button.dart';

const _email = 'reader@example.invalid';

class _Service {
  var time = DateTime.utc(2026, 1, 1);
  int sends = 0, verifies = 0;
  bool coolingDown = false;
  int ttl = 97;
  String? last;
  http.Response _reply(Map<String, dynamic> content, [int code = 200]) =>
      http.Response.bytes(
        utf8.encode(jsonEncode(content)),
        code,
        headers: {'content-type': 'application/json'},
      );
  late final api = AuthApiClient(
    baseUrl: 'https://auth.example.invalid',
    clock: () => time,
    httpClient: MockClient((r) async {
      if (r.url.path.endsWith('/challenges')) {
        sends++;
        if (coolingDown) {
          return _reply({
            'error': {'code': 'resend_cooldown', 'retry_after_seconds': 8},
          }, 429);
        }
        return _reply({
          'challenge_id': 'fixture-$sends',
          'resend_after_seconds': 20,
          'expires_in_seconds': ttl,
        });
      }
      verifies++;
      last = jsonDecode(r.body)['code'] as String;
      return _reply({
        'error': {'code': 'invalid_code', 'remaining_attempts': 3},
      }, 400);
    }),
  );
}

Future<void> _mount(
  WidgetTester tester,
  _Service server, {
  bool landscape = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = landscape
      ? const Size(740, 320)
      : const Size(312, 628);
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(() {
    tester.view.reset();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authApiClientProvider.overrideWithValue(server.api),
        authSessionStoreProvider.overrideWithValue(InMemoryAuthSessionStore()),
      ],
      child: MaterialApp(
        theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.dark)
            .copyWith(
              platform: landscape ? TargetPlatform.iOS : TargetPlatform.android,
            ),
        home: const Scaffold(
          resizeToAvoidBottomInset: false,
          body: Align(
            alignment: Alignment.bottomCenter,
            child: EmailAuthSheet(),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  final input = find.byKey(kEmailAuthAddressInputKey);
  await tester.enterText(input, _email);
  tester.view.viewInsets = FakeViewPadding(bottom: landscape ? 176 : 289);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

Future<void> _press(WidgetTester tester, String label) async {
  final button = find.text(label);
  await Scrollable.ensureVisible(tester.element(button), alignment: .5);
  await tester.pumpAndSettle();
  expect(button.hitTestable(), findsOneWidget);
  await tester.tap(button);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}

void main() {
  test(
    'resend throttling does not reset verification lifetime or affect a different address',
    () async {
      final service = _Service();
      final window = EmailCodeWindow(service.api.localTime);
      final ticket = await service.api.requestEmailChallenge(_email);
      expect(ticket.maskedEmail, 'r***@example.invalid');
      window.issue(ticket);
      service.time = service.time.add(const Duration(milliseconds: 21010));
      window.waitToSend(_email, 40);
      expect(window.remaining(_email), (resend: 40, validity: 76, verify: 0));
      window.verificationFailed(
        const AuthException(
          code: AuthErrorCode.rateLimited,
          userMessage: 'retry',
          retryAfterSeconds: 8,
        ),
      );
      expect(window.remaining(_email).verify, 8);
      window.verificationFailed(
        const AuthException(
          code: AuthErrorCode.codeSuperseded,
          userMessage: 'old code',
          remainingAttempts: 2,
        ),
      );
      expect(window.remaining(_email).validity, 76);
      window.verificationFailed(
        const AuthException(
          code: AuthErrorCode.tooManyAttempts,
          userMessage: 'invalidated',
        ),
      );
      expect(window.remaining(_email).validity, 0);
      window.changeAddress();
      expect(window.remaining('next@example.invalid').resend, 0);
      expect(window.remaining(' READER@example.invalid ').resend, 40);
    },
  );

  test('invalid challenge lifetimes fail closed', () async {
    final service = _Service()..ttl = -1;
    await expectLater(
      service.api.requestEmailChallenge(_email),
      throwsA(isA<AuthException>()),
    );
  });

  for (final landscape in [true, false]) {
    testWidgets(
      '200% with keyboard: foreground catch-up and expired challenge cannot verify (landscape $landscape)',
      (tester) async {
        final service = _Service();
        try {
          await _mount(tester, service, landscape: landscape);
          await _press(tester, LingferStrings.sendSixDigitCode);
          expect(
            find.text(LingferStrings.resendCountdownLabel(20)),
            findsOneWidget,
          );
          expect(find.textContaining('r***@example.invalid'), findsOneWidget);
          expect(find.textContaining(_email), findsNothing);
          final transition = tester.binding.handleAppLifecycleStateChanged;
          transition(AppLifecycleState.inactive);
          transition(AppLifecycleState.hidden);
          transition(AppLifecycleState.paused);
          service.time = service.time.add(const Duration(seconds: 80));
          transition(AppLifecycleState.hidden);
          transition(AppLifecycleState.inactive);
          transition(AppLifecycleState.resumed);
          await tester.pumpAndSettle();
          expect(find.text(LingferAuthStrings.validity(17)), findsOneWidget);
          expect(
            find.text(LingferStrings.resendVerificationCode),
            findsOneWidget,
          );
          service.time = service.time.add(const Duration(seconds: 20));
          await tester.pump(const Duration(seconds: 1));
          await tester.pumpAndSettle();
          expect(
            find.text(LingferStrings.codeExpiredInlineHint),
            findsOneWidget,
          );
          expect(
            tester.widget<TextField>(find.byKey(kEmailAuthOtpInputKey)).enabled,
            isFalse,
          );
          await _press(tester, LingferStrings.resendVerificationCode);
          expect(service.sends, 2);
          expect(service.verifies, 0);
          expect(
            tester.widget<TextField>(find.byKey(kEmailAuthOtpInputKey)).enabled,
            isTrue,
          );
        } finally {
          await _close(tester);
        }
      },
    );
  }

  testWidgets(
    'initial rate limit disables the button and keyboard submission until the deadline',
    (tester) async {
      final service = _Service()..coolingDown = true;
      try {
        await _mount(tester, service);
        await _press(tester, LingferStrings.sendSixDigitCode);
        expect(service.sends, 1);
        expect(find.text(LingferAuthStrings.waitForCode(8)), findsOneWidget);
        expect(
          tester
              .widget<LingferPrimaryButton>(find.byType(LingferPrimaryButton))
              .onPressed,
          isNull,
        );
        await tester.showKeyboard(find.byKey(kEmailAuthAddressInputKey));
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await tester.pumpAndSettle();
        expect(service.sends, 1);
        service.time = service.time.add(const Duration(seconds: 9));
        service.coolingDown = false;
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        await _press(tester, LingferStrings.sendSixDigitCode);
        expect(service.sends, 2);
      } finally {
        await _close(tester);
      }
    },
  );

  testWidgets(
    'ambiguous clipboard stays local and a complete message with a date sends only its code',
    (tester) async {
      final service = _Service();
      try {
        await _mount(tester, service);
        await _press(tester, LingferStrings.sendSixDigitCode);
        final input = find.byKey(kEmailAuthOtpInputKey);
        for (final message in [
          '2026-12-26',
          '1234567',
          '上次 101020，最新 807799',
        ]) {
          await tester.enterText(input, message);
          await tester.pumpAndSettle();
          expect(service.verifies, 0);
          expect(find.text(LingferAuthStrings.ambiguous), findsOneWidget);
        }
        await tester.enterText(input, '2026-12-26 18:04 语渡 ９４１３０８，10 分钟内有效');
        await tester.pumpAndSettle();
        expect(service.verifies, 1);
        expect(service.last, '941308');
        expect(find.text(LingferAuthStrings.ambiguous), findsNothing);
        expect(tester.takeException(), isNull);
      } finally {
        await _close(tester);
      }
    },
  );
}
