import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/errors/app_error.dart';
import 'package:lingfer/features/settings/ui/settings_ai_status.dart';

import '../../app/independent_profile.dart';
import '../../app/shell_fixture.dart';

AiClient _client(AppDatabase db, {MockClient? mock}) {
  final ai = AiClient(
    vocabDao: db.vocabDao,
    proxyUrl: 'https://api.lingfer.cn/v1/ai',
    appSecret: 'test-only',
    fixedInstallId: 'fixture',
    httpClient: mock ?? MockClient((_) async => fail('No network expected')),
  );
  addTearDown(ai.dispose);
  return ai;
}

Future<AppDatabase> _database({bool separate = false}) async {
  final db = separate ? independentProfile() : AppDatabase.inMemory();
  addTearDown(db.close);
  await db.vocabDao.putCachedAiResponse(
    key: 'fixture',
    jsonValue: 'private cached text',
    createdAt: DateTime.now(),
  );
  return db;
}

Future<ProviderContainer> _open(
  WidgetTester tester,
  AiClient ai,
  TargetPlatform platform,
) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = platform == TargetPlatform.iOS
      ? const Size(740, 320)
      : const Size(320, 640);
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  final container = ProviderContainer(
    overrides: [aiClientProvider.overrideWithValue(ai)],
  );
  addTearDown(() {
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    tester.view.reset();
    container.dispose();
  });
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: LingferAppTheme.buildMaterialTheme(
          LingferThemeKind.dark,
        ).copyWith(platform: platform),
        home: const Scaffold(body: SettingsAiStatus()),
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(find.text(LingferPrivacyStrings.off), findsOneWidget);
  await tester.tap(find.byKey(const Key('settings_ai_privacy')));
  await tester.pumpAndSettle();
  expect(ai.aliyunAllowed, isFalse);
  expect(find.textContaining('private cached text'), findsNothing);
  return container;
}

Future<void> _press(WidgetTester tester, Finder target) async {
  await Scrollable.ensureVisible(tester.element(target), alignment: .5);
  await tester.pumpAndSettle();
  expect(target.hitTestable(), findsOneWidget);
  await tester.tap(target);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

void main() {
  final toggle = find.byKey(const Key('allow_aliyun_ai'));
  final clear = find.byKey(const Key('clear_ai_cache'));
  final confirm = find.text(LingferPrivacyStrings.clear).last;
  test(
    'clear invalidates a late response without deleting books, definitions or examples',
    () async {
      final db = await _database();
      await populateShell(db);
      final bookCount = (await db.booksDao.getAllBooks()).length;
      final records = await db.vocabDao.getAllVocabWithSource();
      final saved = await db.select(db.vocabContexts).get();
      expect(saved, isNotEmpty);
      final started = Completer<void>();
      final response = Completer<http.Response>();
      final client = _client(
        db,
        mock: MockClient((request) async {
          started.complete();
          return response.future;
        }),
      );
      client.allowAliyunForSession(true);
      final pending = expectLater(
        client.translate(text: 'This is pending.'),
        throwsA(isA<LingferError>()),
      );
      await started.future;
      expect(await client.clearLocalCache(), 1);
      expect(client.aliyunAllowed, isFalse);
      client.allowAliyunForSession(true);
      response.complete(http.Response('{"translation_zh":"late"}', 200));
      await pending;
      expect(await client.watchCacheCount().first, 0);
      expect(await db.select(db.vocabContexts).get(), unorderedEquals(saved));
      expect(
        (await db.vocabDao.getAllVocabWithSource()).length,
        records.length,
      );
      expect((await db.booksDao.getAllBooks()).length, bookCount);
    },
  );

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets(
      '$platform cache control at 200% supports cancel, confirm and offline state',
      (tester) async {
        final db = (await tester.runAsync(_database))!;
        final ai = _client(db);
        await _open(tester, ai, platform);
        await _press(tester, toggle);
        expect(ai.aliyunAllowed, isTrue);
        await _press(tester, clear);
        await _press(tester, find.text(LingferStrings.cancel).last);
        expect(ai.aliyunAllowed, isTrue);
        expect(find.text(LingferPrivacyStrings.count(1)), findsOneWidget);
        await _press(tester, clear);
        await _press(tester, confirm);
        expect(ai.aliyunAllowed, isFalse);
        expect(tester.widget<CupertinoSwitch>(toggle).value, isFalse);
        expect(find.text(LingferPrivacyStrings.count(0)), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text(LingferPrivacyStrings.off), findsOneWidget);
      },
    );
  }

  testWidgets(
    'a dialog for the previous local profile cannot clear either cache after a switch',
    (tester) async {
      final a = _client((await tester.runAsync(_database))!);
      final b = _client(
        (await tester.runAsync(() => _database(separate: true)))!,
      );
      final container = await _open(tester, a, TargetPlatform.android);
      await _press(tester, clear);
      container.updateOverrides([aiClientProvider.overrideWithValue(b)]);
      await tester.pumpAndSettle();
      await _press(tester, confirm);
      for (final ai in [a, b]) {
        expect(await tester.runAsync(() => ai.watchCacheCount().first), 1);
      }
    },
  );
}
