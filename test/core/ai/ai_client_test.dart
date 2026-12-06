import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/errors/app_error.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.inMemory();
  });

  tearDown(() async {
    await db.close();
  });

  test('T3.2 AiClient hits SQLite cache without duplicate HTTP requests', () async {
    var networkCalls = 0;
    final mockHttp = MockClient((request) async {
      networkCalls++;
      expect(request.headers['X-App-Secret'], 'sec-123');
      expect(request.headers['X-Install-Id'], isNotEmpty);
      return http.Response.bytes(
        utf8.encode(
          jsonEncode(<String, dynamic>{'sense_zh': '着手处理', 'pos': 'v.'}),
        ),
        200,
      );
    });

    final client = AiClient(
      vocabDao: db.vocabDao,
      httpClient: mockHttp,
      proxyUrl: 'https://proxy.example.com',
      appSecret: 'sec-123',
      fixedInstallId: '550e8400-e29b-41d4-a716-446655440000',
    );

    final first = await client.sense(
      word: 'address',
      sentence: 'We must address the root cause.',
    );
    expect(first.senseZh, '着手处理');
    expect(networkCalls, 1);

    final second = await client.sense(
      word: 'address',
      sentence: 'We must address the root cause.',
    );
    expect(second.senseZh, '着手处理');
    expect(networkCalls, 1); // Cached!
  });

  test('T3.2 AiClient retries once on 502 and maps 401/429/503/offline cleanly', () async {
    var attempts = 0;
    final retryHttp = MockClient((_) async {
      attempts++;
      if (attempts == 1) {
        return http.Response('{"error":"upstream"}', 502);
      }
      return http.Response.bytes(
        utf8.encode(
          jsonEncode(<String, dynamic>{'translation_zh': '这是重试成功后的段落译文。'}),
        ),
        200,
      );
    });

    final retryClient = AiClient(
      vocabDao: db.vocabDao,
      httpClient: retryHttp,
      proxyUrl: 'https://proxy.example.com',
      appSecret: 'sec',
      fixedInstallId: '550e8400-e29b-41d4-a716-446655440000',
    );
    expect(await retryClient.translate(text: 'Hello world.'), '这是重试成功后的段落译文。');
    expect(attempts, 2);

    for (final entry in <int, LingferErrorKind>{
      401: LingferErrorKind.unauthorized,
      429: LingferErrorKind.rateLimited,
      503: LingferErrorKind.budgetExceeded,
    }.entries) {
      final errClient = AiClient(
        vocabDao: db.vocabDao,
        httpClient: MockClient((_) async => http.Response('{}', entry.key)),
        proxyUrl: 'https://proxy.example.com',
        appSecret: 'sec',
        fixedInstallId: '550e8400-e29b-41d4-a716-446655440000',
      );
      await expectLater(
        () => errClient.translate(text: 'Status ${entry.key}'),
        throwsA(
          isA<LingferError>().having((e) => e.kind, 'kind', entry.value),
        ),
      );
    }

    final unconfigured = AiClient(
      vocabDao: db.vocabDao,
      proxyUrl: '',
      appSecret: '',
    );
    await expectLater(
      () => unconfigured.cleanupOcr(text: 'raw ocr'),
      throwsA(
        isA<LingferError>().having(
          (e) => e.kind,
          'kind',
          LingferErrorKind.unconfiguredAi,
        ),
      ),
    );
  });

  test('T3.2 only ai_client.dart performs HTTP POST requests across lib/', () {
    final dartFiles = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart') && !f.path.endsWith('.g.dart'));
    for (final file in dartFiles) {
      if (file.path.endsWith('ai_client.dart')) {
        continue;
      }
      final content = file.readAsStringSync();
      expect(content.contains('http.post'), isFalse, reason: file.path);
      expect(content.contains('_httpClient.post'), isFalse, reason: file.path);
    }
  });

  test('Phase C: paragraphSense caches by canonical sorted words and clips <=5 Chinese chars', () async {
    var calls = 0;
    final mockHttp = MockClient((request) async {
      calls++;
      final decodedBody = jsonDecode(request.body) as Map<String, dynamic>;
      expect(decodedBody['task'], 'paragraph_sense');
      return http.Response.bytes(
        utf8.encode(
          jsonEncode(<String, dynamic>{
            'address': '探讨解决核心问题',
            'discipline': '学科',
          }),
        ),
        200,
      );
    });

    final client = AiClient(
      vocabDao: db.vocabDao,
      httpClient: mockHttp,
      proxyUrl: 'https://proxy.example.com',
      appSecret: 'sec-1',
      fixedInstallId: '550e8400-e29b-41d4-a716-446655440000',
    );

    final r1 = await client.paragraphSense(
      paragraph: 'Papers address contemporary disciplines.',
      words: const <String>['discipline', 'address'],
    );
    expect(r1['address'], '探讨解决核'); // Clipped to <= 5 chars
    expect(r1['discipline'], '学科');
    expect(calls, 1);

    // Reversed word order hits the same canonical SQLite cache entry!
    final r2 = await client.paragraphSense(
      paragraph: 'Papers address contemporary disciplines.',
      words: const <String>['address', 'discipline'],
    );
    expect(r2, equals(r1));
    expect(calls, 1);
  });
}
