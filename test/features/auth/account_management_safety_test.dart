import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/features/auth/domain/auth_controller.dart';
import 'package:lingfer/features/auth/domain/auth_models.dart';
import 'package:lingfer/features/auth/ui/account_management_sheet.dart';
import 'package:lingfer/features/auth/ui/settings_account_card.dart';
import 'package:lingfer/features/learning_sync/domain/learning_scope.dart';

class _Accounts extends AuthController {
  int deleted = 0;
  @override
  AuthState build() => _login('first');
  AuthState _login(String user) => AuthState(
    status: AuthStatus.signedIn,
    user: AuthUser(
      id: user,
      maskedEmail: '${user[0]}***@verylongdomain.example.invalid',
      status: 'active',
      planTier: 'free',
      createdAtEpochSeconds: 1,
    ),
    session: AuthSession(
      sessionId: 'local-$user',
      accessToken: 'fixture',
      refreshToken: 'fixture',
      accessExpiresAtEpochSeconds: 1,
      refreshExpiresAtEpochSeconds: 2,
    ),
  );
  void changeAccount() => state = _login('next');
  void endSession() => state = const AuthState.signedOut();
  @override
  Future<void> deleteAccount() async {
    deleted++;
    throw StateError('must not call');
  }
}

class _Profile extends ActiveProfile {
  @override
  String? build() => 'sample';
}

Future<void> _mount(
  WidgetTester tester,
  _Accounts accounts, {
  bool wide = false,
  bool scoped = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = wide ? const Size(740, 320) : const Size(306, 612);
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(() {
    tester.view.reset();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authControllerProvider.overrideWith(() => accounts),
        learningPilotProvider.overrideWithValue(scoped),
        if (scoped) activeProfileProvider.overrideWith(_Profile.new),
      ],
      child: MaterialApp(
        theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.sepia)
            .copyWith(
              platform: wide ? TargetPlatform.iOS : TargetPlatform.android,
            ),
        home: const Scaffold(
          body: SingleChildScrollView(
            padding: EdgeInsets.all(16),
            child: SettingsAccountCard(),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('settings_account_entry_row')));
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

Future<void> _show(WidgetTester tester, Finder item) async {
  await Scrollable.ensureVisible(tester.element(item), alignment: .5);
  await tester.pumpAndSettle();
  expect(item.hitTestable(), findsOneWidget);
  expect(tester.takeException(), isNull);
}

Future<void> _confirm(WidgetTester tester) async {
  final open = find.text(LingferStrings.deleteAccountAction);
  await _show(tester, open);
  await tester.tap(open);
  await tester.pumpAndSettle();
  expect(find.text(LingferStrings.deleteAccountSheetTitle), findsOneWidget);
  final top = find.descendant(
    of: find.byType(AccountManagementSheet),
    matching: find.byType(Scrollable),
  );
  expect(tester.state<ScrollableState>(top.first).position.pixels, 0);
  expect(tester.takeException(), isNull);
}

void main() {
  for (final wide in [true, false]) {
    testWidgets(
      'at 200% a session change invalidates even a captured delete callback, wide=$wide',
      (tester) async {
        final fake = _Accounts();
        await _mount(tester, fake, wide: wide);
        await _confirm(tester);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text(LingferStrings.accountSheetTitle), findsOneWidget);
        await _confirm(tester);
        final button = find.text(LingferStrings.confirmPermanentDeleteAccount);
        await _show(tester, button);
        final oldTap = tester
            .widget<CupertinoButton>(
              find.ancestor(of: button, matching: find.byType(CupertinoButton)),
            )
            .onPressed!;
        fake.changeAccount();
        oldTap();
        await tester.pumpAndSettle();
        expect(fake.deleted, 0);
        expect(find.byType(AccountManagementSheet), findsNothing);
        expect(find.textContaining('n***@'), findsOneWidget);
      },
    );
  }

  testWidgets(
    'scoped confirmation warns about isolation, and session expiry dismisses the sheet',
    (tester) async {
      final fake = _Accounts();
      await _mount(tester, fake, scoped: true);
      await _confirm(tester);
      expect(find.text(LingferAuthStrings.eraseLocalTitle), findsOneWidget);
      expect(
        find.text(LingferStrings.deleteAccountLocalKeptTitle),
        findsNothing,
      );
      await _show(tester, find.text(LingferAuthStrings.exportFirst));
      fake.endSession();
      await tester.pumpAndSettle();
      expect(find.byType(AccountManagementSheet), findsNothing);
      expect(fake.deleted, 0);
    },
  );
}
