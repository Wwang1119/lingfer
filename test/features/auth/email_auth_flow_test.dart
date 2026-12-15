import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingfer/app/app.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/features/auth/data/auth_api_client.dart';
import 'package:lingfer/features/auth/data/auth_session_store.dart';
import 'package:lingfer/features/auth/ui/email_auth_sheet.dart';
import 'package:lingfer/features/auth/ui/six_digit_otp_field.dart';
import 'package:lingfer/features/importer/data/v1_migration_service.dart';
import 'package:lingfer/features/library/data/booklist_repository.dart';
import 'package:lingfer/features/settings/ui/settings_screen.dart';

class _FakeAuthBackend {
  String issuedCode = '618402';
  String challengeId = 'chl_test_1';
  String activeAccess = 'lfa_access_1';
  String activeRefresh = 'lfr_refresh_1';
  bool revoked = false;
  bool deleted = false;
  bool failNetwork = false;
  int verifyAttempts = 0;

  late final MockClient client = MockClient((req) async {
    if (failNetwork) {
      throw http.ClientException('Connection refused');
    }
    final path = req.url.path;
    final body = req.body.isNotEmpty
        ? jsonDecode(utf8.decode(req.bodyBytes)) as Map<String, dynamic>
        : const <String, dynamic>{};

    if (req.method == 'POST' && path == '/v1/auth/email/challenges') {
      final email = (body['email'] as String? ?? '').trim().toLowerCase();
      final parts = email.split('@');
      final local = parts.first;
      final masked =
          '${local[0]}***${local[local.length - 1]}@${parts.last}';
      return _jsonResponse(200, <String, dynamic>{
        'challenge_id': challengeId,
        'masked_email': masked,
        'expires_in_seconds': 600,
        'resend_after_seconds': 60,
        'request_id': 'req_chl_1',
      });
    }

    if (req.method == 'POST' && path == '/v1/auth/email/verify') {
      final code = (body['code'] as String? ?? '').trim();
      final email = (body['email'] as String? ?? '').trim().toLowerCase();
      if (code != issuedCode) {
        verifyAttempts += 1;
        final rem = (5 - verifyAttempts).clamp(0, 5);
        return _jsonResponse(400, <String, dynamic>{
          'error': <String, dynamic>{
            'code': 'invalid_code',
            'message': '验证码不正确，还可尝试 $rem 次',
            'remaining_attempts': rem,
          },
          'request_id': 'req_ver_err',
        });
      }
      revoked = false;
      deleted = false;
      final parts = email.split('@');
      final local = parts.first;
      final masked =
          '${local[0]}***${local[local.length - 1]}@${parts.last}';
      final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      return _jsonResponse(200, <String, dynamic>{
        'user': <String, dynamic>{
          'id': 'usr_lingfer_01',
          'masked_email': masked,
          'status': 'active',
          'plan_tier': 'free',
          'is_new_user': true,
          'created_at': nowSec,
          'last_login_at': nowSec,
        },
        'session': <String, dynamic>{
          'session_id': 'ses_01',
          'access_token': activeAccess,
          'refresh_token': activeRefresh,
          'access_expires_at': nowSec + 3600,
          'refresh_expires_at': nowSec + 2592000,
        },
        'request_id': 'req_ver_ok',
      });
    }

    if (req.method == 'GET' && path == '/v1/me') {
      final auth = req.headers['Authorization'] ?? '';
      if (revoked || deleted || auth != 'Bearer $activeAccess') {
        return _jsonResponse(401, <String, dynamic>{
          'error': <String, dynamic>{
            'code': 'session_invalid',
            'message': '会话已失效',
          },
        });
      }
      final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      return _jsonResponse(200, <String, dynamic>{
        'user': <String, dynamic>{
          'id': 'usr_lingfer_01',
          'masked_email': 'r***r@mail.example',
          'status': 'active',
          'plan_tier': 'free',
          'created_at': nowSec - 100,
          'last_login_at': nowSec,
        },
        'session': <String, dynamic>{
          'session_id': 'ses_01',
          'access_expires_at': nowSec + 3600,
          'refresh_expires_at': nowSec + 2592000,
        },
      });
    }

    if (req.method == 'POST' && path == '/v1/auth/refresh') {
      if (revoked || deleted || body['refresh_token'] != activeRefresh) {
        return _jsonResponse(401, <String, dynamic>{
          'error': <String, dynamic>{
            'code': 'refresh_invalid',
            'message': '刷新令牌已失效',
          },
        });
      }
      activeAccess = 'lfa_access_rotated';
      activeRefresh = 'lfr_refresh_rotated';
      final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      return _jsonResponse(200, <String, dynamic>{
        'user': <String, dynamic>{
          'id': 'usr_lingfer_01',
          'masked_email': 'r***r@mail.example',
          'status': 'active',
          'plan_tier': 'free',
          'created_at': nowSec - 100,
          'last_login_at': nowSec,
        },
        'session': <String, dynamic>{
          'session_id': 'ses_01',
          'access_token': activeAccess,
          'refresh_token': activeRefresh,
          'access_expires_at': nowSec + 3600,
          'refresh_expires_at': nowSec + 2592000,
        },
      });
    }

    if (req.method == 'POST' && path == '/v1/auth/logout') {
      revoked = true;
      return _jsonResponse(200, <String, dynamic>{'revoked': true});
    }

    if (req.method == 'DELETE' && path == '/v1/me') {
      final auth = req.headers['Authorization'] ?? '';
      if (auth != 'Bearer $activeAccess') {
        return _jsonResponse(401, <String, dynamic>{
          'error': <String, dynamic>{
            'code': 'session_invalid',
            'message': '未授权',
          },
        });
      }
      deleted = true;
      revoked = true;
      return _jsonResponse(200, <String, dynamic>{'deleted': true});
    }

    return _jsonResponse(404, <String, dynamic>{});
  });

  static http.Response _jsonResponse(int status, Map<String, dynamic> data) {
    return http.Response.bytes(
      utf8.encode(jsonEncode(data)),
      status,
      headers: const <String, String>{
        'content-type': 'application/json; charset=utf-8',
      },
    );
  }
}

void main() {
  testWidgets(
    'Email login flow, error prompt, cold-restart session restore, sign-out, and account deletion preserve local books',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(() => tester.runAsync(db.close));

      // Seed a local book to prove sign-out & account deletion never wipe local books!
      final seededBook = Book(
        id: 'local-book-1',
        title: 'Walden',
        author: 'Henry David Thoreau',
        sourceType: 'epub',
        filePath: '/tmp/walden.epub',
        addedAt: DateTime(2026, 12, 9),
        progressPercent: 0.42,
      );
      await tester.runAsync(() async {
        await db.into(db.books).insert(seededBook);
      });

      final backend = _FakeAuthBackend();
      final secureStore = InMemoryAuthSessionStore();
      final apiClient = AuthApiClient(
        httpClient: backend.client,
        baseUrl: 'https://auth.example',
      );

      Widget buildHarness({LingferThemeKind theme = LingferThemeKind.light}) {
        return ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            authSessionStoreProvider.overrideWithValue(secureStore),
            authApiClientProvider.overrideWithValue(apiClient),
          ],
          child: MaterialApp(
            theme: LingferAppTheme.buildMaterialTheme(theme),
            home: const SettingsScreen(),
          ),
        );
      }

      await tester.pumpWidget(buildHarness());
      await tester.pumpAndSettle();

      // 1. Settings entry shows 邮箱登录 card and updated privacy summary (no "无需注册账号")
      expect(find.text(LingferStrings.emailLoginEntryTitle), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text(LingferStrings.privacyAndAbout),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('无需注册账号'), findsNothing);
      expect(find.text(LingferStrings.privacySummary), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text(LingferStrings.emailLoginEntryTitle),
        -150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      // 2. Open Email Login Sheet and verify distinct auth network error message when offline
      await tester.tap(find.text(LingferStrings.emailLoginEntryTitle));
      await tester.pumpAndSettle();
      expect(find.text(LingferStrings.emailLoginSheetTitle), findsOneWidget);

      backend.failNetwork = true;
      await tester.enterText(
        find.byKey(kEmailAuthAddressInputKey),
        'reader@mail.example',
      );
      await tester.pump();
      await tester.tap(find.text(LingferStrings.sendSixDigitCode));
      await tester.pumpAndSettle();
      expect(find.text('无法连接账号服务，请检查网络后重试'), findsOneWidget);

      // 3. Reconnect network, request code, see 60s countdown, test wrong code then valid code
      backend.failNetwork = false;
      await tester.tap(find.text(LingferStrings.sendSixDigitCode));
      await tester.pumpAndSettle();

      expect(find.text(LingferStrings.verifyCodeSheetTitle), findsOneWidget);
      expect(find.textContaining('r***r@mail.example'), findsOneWidget);
      expect(find.text(LingferStrings.resendCountdownLabel(60)), findsOneWidget);

      // Wrong 6-digit code displays remaining attempts
      await tester.enterText(find.byKey(kEmailAuthOtpInputKey), '111111');
      await tester.pumpAndSettle();
      expect(find.text('验证码不正确，还可尝试 4 次'), findsOneWidget);

      // Paste full SMS/email text containing the real 6-digit code -> auto-extracts & signs in!
      await tester.enterText(
        find.byKey(kEmailAuthOtpInputKey),
        '【语渡】登录验证码 618402',
      );
      await tester.pumpAndSettle();

      // Sheet closes and Settings displays masked email + 已登录 status badge
      expect(find.text('r***r@mail.example'), findsOneWidget);
      expect(find.text(LingferStrings.accountStatusActive), findsOneWidget);
      expect(secureStore.rawJson, isNotNull);

      // 4. Simulate cold app restart with a fresh ProviderScope reading from secureStore
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.pumpWidget(buildHarness(theme: LingferThemeKind.sepia));
      await tester.pumpAndSettle();

      expect(find.text('r***r@mail.example'), findsOneWidget);
      expect(find.text(LingferStrings.accountStatusActive), findsOneWidget);

      // 5. Open Account Management Sheet -> inspect Cloud vs Device data boundary -> Delete Account
      await tester.tap(find.text('r***r@mail.example'));
      await tester.pumpAndSettle();
      expect(find.text(LingferStrings.accountDataBoundaryTitle), findsOneWidget);
      expect(find.text(LingferStrings.accountCloudDataTitle), findsOneWidget);
      expect(find.text(LingferStrings.accountDeviceDataTitle), findsOneWidget);

      await tester.ensureVisible(find.text(LingferStrings.deleteAccountAction));
      await tester.pumpAndSettle();
      await tester.tap(find.text(LingferStrings.deleteAccountAction));
      await tester.pumpAndSettle();
      expect(find.text(LingferStrings.deleteAccountSheetTitle), findsOneWidget);
      expect(
        find.text(LingferStrings.deleteAccountCloudImpactTitle),
        findsOneWidget,
      );
      expect(
        find.text(LingferStrings.deleteAccountLocalKeptTitle),
        findsOneWidget,
      );

      await tester.ensureVisible(
        find.text(LingferStrings.confirmPermanentDeleteAccount),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(LingferStrings.confirmPermanentDeleteAccount));
      await tester.pumpAndSettle();

      // Account is deleted on server & cleared locally, while local SQLite book remains intact!
      expect(backend.deleted, isTrue);
      expect(secureStore.rawJson, isNull);
      expect(find.text(LingferStrings.emailLoginEntryTitle), findsOneWidget);

      final remainingBooks = await tester.runAsync(
        () => db.select(db.books).get(),
      );
      expect(remainingBooks, hasLength(1));
      expect(remainingBooks!.single.title, 'Walden');
    },
  );

  testWidgets(
    'Narrow 344dp viewport renders SettingsAccountCard and EmailAuthSheet across Dark theme with zero overflow',
    (tester) async {
      tester.view.physicalSize = const Size(344 * 3, 780 * 3);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final secureStore = InMemoryAuthSessionStore();
      final backend = _FakeAuthBackend();
      final apiClient = AuthApiClient(
        httpClient: backend.client,
        baseUrl: 'https://auth.example',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            authSessionStoreProvider.overrideWithValue(secureStore),
            authApiClientProvider.overrideWithValue(apiClient),
          ],
          child: MaterialApp(
            theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.dark),
            home: const SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text(LingferStrings.emailLoginEntryTitle));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.enterText(
        find.byKey(kEmailAuthAddressInputKey),
        'fold_user@inbox.example',
      );
      await tester.pump();
      await tester.tap(find.text(LingferStrings.sendSixDigitCode));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Sign in, then verify Sign Out clears session cleanly
      await tester.enterText(find.byKey(kEmailAuthOtpInputKey), '618402');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('f***r@inbox.example'), findsOneWidget);

      await tester.tap(find.text('f***r@inbox.example'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(LingferStrings.signOutAction));
      await tester.pumpAndSettle();

      expect(backend.revoked, isTrue);
      expect(secureStore.rawJson, isNull);
      expect(find.text(LingferStrings.emailLoginEntryTitle), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Full LingferApp shell mounts EmailAuthSheet above FloatingCapsuleNavBar without obstructing send-code button',
    (tester) async {
      tester.view.physicalSize = const Size(393 * 3, 852 * 3);
      tester.view.devicePixelRatio = 3.0;
      final prevFatal = WidgetController.hitTestWarningShouldBeFatal;
      WidgetController.hitTestWarningShouldBeFatal = true;
      addTearDown(() {
        WidgetController.hitTestWarningShouldBeFatal = prevFatal;
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final secureStore = InMemoryAuthSessionStore();
      final backend = _FakeAuthBackend();
      final apiClient = AuthApiClient(
        httpClient: backend.client,
        baseUrl: 'https://auth.example',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            v1MigrationBannerProvider.overrideWith((_) async => 0),
            booklistCatalogProvider.overrideWith(
              (_) async => const <BooklistItem>[],
            ),
            authSessionStoreProvider.overrideWithValue(secureStore),
            authApiClientProvider.overrideWithValue(apiClient),
          ],
          child: const LingferApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Settings tab via FloatingCapsuleNavBar
      await tester.tap(find.text(LingferStrings.tabSettings));
      await tester.pumpAndSettle();

      // Open EmailAuthSheet -> must mount on root Navigator above FloatingCapsuleNavBar!
      await tester.tap(find.text(LingferStrings.emailLoginEntryTitle));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(kEmailAuthAddressInputKey),
        'simulator_test@mail.example',
      );
      await tester.pump();

      // Fatal hit-test check: FloatingCapsuleNavBar must NOT intercept or cover 获取 6 位验证码!
      await tester.tap(find.text(LingferStrings.sendSixDigitCode));
      await tester.pumpAndSettle();

      expect(find.text(LingferStrings.verifyCodeSheetTitle), findsOneWidget);
    },
  );
}
