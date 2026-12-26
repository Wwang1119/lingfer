import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoTextField;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:lingfer/app/developer_strings.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/features/settings/ui/dev_ai_config_sheet.dart';
import 'package:lingfer/features/settings/ui/settings_ai_status.dart';
import 'package:lingfer/shared/widgets/widgets.dart';

import '../../core/ai/development_fixture.dart';

final _openPanel = find.byKey(const Key('panel'));
final _address = find.byKey(const Key('dev_ai_gateway_input'));
final _credential = find.byKey(const Key('dev_ai_proxy_secret_input'));
final _save = find.byKey(const Key('dev_ai_save_button'));
final _connect = find.byKey(const Key('dev_ai_activate_button'));
final _approve = find.text(LingferDeveloperStrings.confirm);
final _clear = find.text(LingferDeveloperStrings.clear);

Future<void> _show(WidgetTester tester, Finder widget) async {
  // Settle the previous field's keyboard and cursor scroll before moving.
  await tester.pumpAndSettle();
  await Scrollable.ensureVisible(tester.element(widget), alignment: .5);
  await tester.pumpAndSettle();
  expect(widget.hitTestable(), findsOneWidget);
}

Future<void> _press(WidgetTester tester, Finder widget) async {
  await _show(tester, widget);
  await tester.tap(widget);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

Future<AiClient> _open(
  WidgetTester tester,
  DevelopmentFixture store, {
  TargetPlatform platform = TargetPlatform.android,
  bool compiled = false,
}) async {
  final db = AppDatabase.inMemory();
  final ai = AiClient(
    vocabDao: db.vocabDao,
    devStore: store,
    proxyUrl: compiled ? 'https://api.lingfer.cn/v1/ai' : '',
    appSecret: compiled ? 'test-only' : '',
    httpClient: MockClient((_) async => fail('Settings must never send data')),
  );
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = platform == TargetPlatform.iOS
      ? const Size(740, 320)
      : const Size(320, 640);
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(() async {
    tester.view.reset();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    ai.dispose();
    await db.close();
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [aiClientProvider.overrideWithValue(ai)],
      child: MaterialApp(
        theme: LingferAppTheme.buildMaterialTheme(
          LingferThemeKind.dark,
        ).copyWith(platform: platform),
        home: Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: [
                TextButton(
                  key: const Key('panel'),
                  onPressed: () => LingferBottomSheetShell.show<void>(
                    context: context,
                    builder: (_) => const DevAiConfigSheet(),
                  ),
                  child: const Text('Open'),
                ),
                const SettingsAiStatus(),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await _press(tester, _openPanel);
  return ai;
}

void main() {
  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets(
      'Consent identifies destination, privacy can stop immediately on $platform',
      (tester) async {
        final store = DevelopmentFixture();
        final ai = await _open(tester, store, platform: platform);
        expect(ai.isConfigured, isFalse);
        expect(find.text(LingferDeveloperStrings.reuse), findsOneWidget);
        final input = tester.widget<CupertinoTextField>(_credential);
        expect(input.controller!.text, isEmpty);
        expect(input.obscureText, isTrue);
        await _press(tester, _connect);
        expect(
          find.text(LingferDeveloperStrings.disclosure(proxy.customGateway)),
          findsOneWidget,
        );
        expect(find.textContaining(proxy.proxyAppSecret), findsNothing);
        await _press(tester, find.text(LingferStrings.cancel));
        expect(store.writes, 0);
        await _press(tester, _connect);
        await _press(tester, _approve);
        expect(store.writes, 1);
        expect(ai.developerProxyActive, isTrue);
        expect(find.text(LingferDeveloperStrings.active), findsOneWidget);
        await _press(tester, find.byKey(const Key('settings_ai_privacy')));
        await _press(tester, find.text(LingferDeveloperStrings.stop));
        expect(ai.isConfigured, isFalse);
        expect(store.clears, 0);
        expect(find.text(LingferDeveloperStrings.stop), findsNothing);
      },
    );
    testWidgets(
      'Changed URL needs a fresh credential, failed save preserves draft on $platform',
      (tester) async {
        final store = DevelopmentFixture()..unreadable = true;
        final ai = await _open(tester, store, platform: platform);
        expect(find.text(LingferDeveloperStrings.readFailed), findsOneWidget);
        expect(_save, findsNothing);
        store.unreadable = false;
        await _press(tester, find.text(LingferStrings.retry));
        expect(store.reads, 2);
        tester.view.viewInsets = const FakeViewPadding(bottom: 142);
        await tester.pumpAndSettle();
        await _show(tester, _credential);
        await tester.enterText(_credential, 'only-first');
        await _show(tester, _address);
        await tester.enterText(_address, legacy.customGateway);
        await tester.pumpAndSettle();
        expect(
          tester.widget<CupertinoTextField>(_credential).controller!.text,
          isEmpty,
        );
        tester.view.resetViewInsets();
        await _press(tester, _save);
        expect(
          find.text(LingferDeveloperStrings.credentialInvalid),
          findsOneWidget,
        );
        expect(store.writes, 0);
        await _show(tester, _credential);
        await tester.enterText(_credential, legacy.proxyAppSecret);
        store.unwritable = true;
        await _press(tester, _save);
        expect(find.text(LingferDeveloperStrings.writeFailed), findsOneWidget);
        expect(store.stored, proxy);
        store.unwritable = false;
        await _press(tester, _save);
        expect(store.stored.customGateway, legacy.customGateway);
        expect(store.stored.proxyAppSecret, legacy.proxyAppSecret);
        expect(ai.isConfigured, isFalse);
      },
    );
  }

  testWidgets(
    'Switching to v2 hides and drops the old model, even after validation failed',
    (tester) async {
      final store = DevelopmentFixture()..stored = legacy;
      await _open(tester, store);
      final model = find.byKey(const Key('dev_ai_model_input'));
      await _show(tester, model);
      await tester.enterText(model, 'invalid model name');
      await _press(tester, _save);
      expect(find.text(LingferDeveloperStrings.modelInvalid), findsOneWidget);
      await _press(tester, find.text(LingferDeveloperStrings.current));
      expect(model, findsNothing);
      expect(find.text(LingferDeveloperStrings.modelInvalid), findsNothing);
      await _press(tester, _save);
      expect(store.stored.modelName, isEmpty);
      expect(store.stored.proxyAppSecret, legacy.proxyAppSecret);
    },
  );

  testWidgets(
    'Dismissing or revoking during confirmation cannot enable a later saved proxy',
    (tester) async {
      final store = DevelopmentFixture();
      final ai = await _open(tester, store);
      await _press(tester, _connect);
      await ai.clearLocalCache();
      await _press(tester, _approve);
      expect(store.writes, 0);
      expect(ai.isConfigured, isFalse);
      store.gate = Completer<void>();
      await _press(tester, _connect);
      await _press(tester, _approve);
      expect(store.writes, 1);
      await _press(tester, find.text(LingferStrings.close));
      store.gate!.complete();
      await tester.pumpAndSettle();
      expect(ai.isConfigured, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Configured endpoint skips local reads and does not clear until confirmed',
    (tester) async {
      final store = DevelopmentFixture();
      final ai = await _open(tester, store, compiled: true);
      expect(store.reads, 0);
      expect(_address, findsNothing);
      expect(_connect, findsNothing);
      expect(find.text(LingferDeveloperStrings.configured), findsOneWidget);
      ai.allowAliyunForSession(true);
      await _press(tester, _clear);
      await _press(tester, find.text(LingferStrings.cancel));
      expect(store.clears, 0);
      await _press(tester, _clear);
      await _press(tester, _clear.last);
      expect(store.clears, 1);
      expect(store.writes, 0);
      expect(ai.aliyunAllowed, isTrue);
    },
  );
}
