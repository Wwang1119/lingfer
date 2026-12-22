import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show MaterialApp, Scaffold;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/errors/app_error.dart';
import 'package:lingfer/features/reader/domain/book_context_envelope.dart';
import 'package:lingfer/features/settings/ui/settings_privacy_sheet.dart';

void main() {
  const endpoint = 'https://api.lingfer.cn/v1/ai';
  const passage = BookContextEnvelope(
    bookId: 'test',
    bookPrefix: 'Preface',
    chapterPath: 'One',
    targetPassage: 'A test passage.',
    style: ComprehensionGuideStyle.literary,
  );
  final blocked = throwsA(
    isA<LingferError>().having(
      (e) => e.kind,
      'kind',
      LingferErrorKind.unconfiguredAi,
    ),
  );
  late AppDatabase db;
  late AiClient client;
  late List<http.Request> requests;

  setUp(() {
    db = AppDatabase.inMemory();
    requests = [];
    client = AiClient(
      vocabDao: db.vocabDao,
      proxyUrl: endpoint,
      appSecret: 'test-only',
      fixedInstallId: '550e8400-e29b-41d4-a716-446655440000',
      httpClient: MockClient((req) async {
        requests.add(req);
        final body = jsonDecode(req.body);
        if (body['stream'] == true) {
          final delta = jsonEncode({'delta': '{"translation_zh":"streamed"}'});
          return http.Response('data: $delta\n\ndata: [DONE]\n\n', 200);
        }
        if (body['input']['text'] == 'retry') {
          client.allowAliyunForSession(false);
          return http.Response('{}', 502);
        }
        return http.Response('{"translation_zh":"mock"}', 200);
      }),
    );
  });
  tearDown(() async => db.close());

  test('Aliyun config alone sends no JSON, SSE, prefetch or OCR', () async {
    expect(await client.hasActiveEndpoint(), isFalse);
    expect(client.isConfigured, isFalse);
    await expectLater(
      client.paragraphSense(paragraph: 'A word.', words: ['word']),
      blocked,
    );
    await expectLater(client.cleanupOcr(text: 'test'), blocked);
    await expectLater(
      client.streamPassageExplain(envelope: passage).drain<void>(),
      blocked,
    );
    expect(requests, isEmpty);
    client.allowAliyunForSession(true);
    expect(await client.translate(text: 'example'), 'mock');
    expect(requests.single.url.toString(), endpoint);
    expect(requests.single.headers['X-App-Secret'], 'test-only');
    expect(
      requests.single.headers['X-Install-Id'],
      '550e8400-e29b-41d4-a716-446655440000',
    );
    client.allowAliyunForSession(false);
    expect(await client.translate(text: 'example'), 'mock'); // Local cache.
    await expectLater(client.translate(text: 'new'), blocked);
    expect(requests.length, 1);
  });

  test(
    'SSE includes context after consent without sending local book ID',
    () async {
      client.allowAliyunForSession(true);
      final result = await client
          .streamContextualTranslate(envelope: passage)
          .last;
      expect(result.value, 'streamed');
      final body = jsonDecode(requests.single.body);
      expect(body['task'], 'contextual_translate');
      expect(body['stream'], isTrue);
      expect(body['input'], passage.toTaskInputMap());
      expect(body['input'].containsKey('bookId'), isFalse);
    },
  );

  test('revocation between attempts suppresses retry', () async {
    client.allowAliyunForSession(true);
    await expectLater(client.translate(text: 'retry'), blocked);
    expect(requests.length, 1);
  });

  test('wrong scheme, path or missing token stays disabled', () async {
    for (final (url, token) in [
      ('http://api.lingfer.cn/v1/ai', 'test'),
      ('https://api.lingfer.cn/wrong', 'test'),
      (endpoint, ''),
    ]) {
      final invalid = AiClient(
        vocabDao: db.vocabDao,
        proxyUrl: url,
        appSecret: token,
      );
      invalid.allowAliyunForSession(true);
      expect(invalid.canEnableAliyun, isFalse);
      expect(await invalid.hasActiveEndpoint(), isFalse);
    }
  });

  testWidgets('privacy sheet controls the same session and starts offline', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [aiClientProvider.overrideWithValue(client)],
        child: MaterialApp(
          theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.light),
          home: const Scaffold(body: SettingsPrivacySheet()),
        ),
      ),
    );
    final toggle = find.byKey(const Key('allow_aliyun_ai'));
    expect(tester.widget<CupertinoSwitch>(toggle).value, isFalse);
    expect(find.textContaining('DeepSeek'), findsOneWidget);
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    for (final value in [true, false]) {
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(client.isConfigured, value);
    }
    expect(requests, isEmpty);
  });
}
