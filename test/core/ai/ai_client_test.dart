import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/errors/app_error.dart';
import 'package:lingfer/features/reader/domain/book_context_envelope.dart';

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
    final iCloudDuplicateRe = RegExp(r' \d+\.dart$');
    final dartFiles = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where(
          (f) =>
              f.path.endsWith('.dart') &&
              !f.path.endsWith('.g.dart') &&
              !iCloudDuplicateRe.hasMatch(f.path),
        );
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

  test('Stage G3: BookContextEnvelopeBuilder + SSE streamContextualTranslate & streamPassageExplain + ai_cache', () async {
    final now = DateTime(2026, 12, 7);
    const bookId = 'g3-paper-1';
    const chId = 'g3-ch-1';
    final book = Book(
      id: bookId,
      title: 'Scaling Autoregressive Decoders',
      author: 'Vaswani et al.',
      sourceType: 'pdf',
      filePath: '/tmp/fake.pdf',
      addedAt: now,
      progressPercent: 0,
    );
    final chapter = const Chapter(
      id: chId,
      bookId: bookId,
      index: 0,
      title: '4 Empirical Evaluation',
    );
    await db.into(db.books).insert(book);
    await db.into(db.chapters).insert(chapter);
    await db.into(db.paragraphs).insert(
          const Paragraph(
            id: 'p0',
            bookId: bookId,
            chapterId: chId,
            index: 0,
            content:
                'Abstract. Key-value memory bandwidth (KVMB) governs latency in autoregressive transformer inference.',
          ),
        );
    await db.into(db.paragraphs).insert(
          const Paragraph(
            id: 'p1',
            bookId: bookId,
            chapterId: chId,
            index: 1,
            content:
                'Encoder layers reduce activation variance across long batches, whereas beam search amplifies memory traffic.',
          ),
        );
    await db.into(db.paragraphs).insert(
          const Paragraph(
            id: 'p2',
            bookId: bookId,
            chapterId: chId,
            index: 2,
            content:
                'We attribute this discrepancy to KVMB saturation as illustrated in Figure 3.',
          ),
        );
    await db.into(db.paragraphs).insert(
          const Paragraph(
            id: 'p3',
            bookId: bookId,
            chapterId: chId,
            index: 3,
            content:
                'Figure 3: Generation latency versus batch size for greedy and beam-4 decoding.',
          ),
        );

    final builder = BookContextEnvelopeBuilder(readerDao: db.readerDao);
    final env1 = await builder.build(
      book: book,
      chapters: <Chapter>[chapter],
      targetPassage:
          'We attribute this discrepancy to KVMB saturation as illustrated in Figure 3.',
      style: ComprehensionGuideStyle.academic,
      anchorParagraphId: 'p2',
    );
    final env2 = await builder.build(
      book: book,
      chapters: <Chapter>[chapter],
      targetPassage: 'Encoder layers reduce activation variance across long batches.',
      style: ComprehensionGuideStyle.academic,
      anchorParagraphId: 'p1',
    );

    // Byte-identical L1 + L2 prefix at the start of XML message!
    final xml1 = env1.toXmlUserMessage();
    final xml2 = env2.toXmlUserMessage();
    expect(xml1.substring(0, 140), equals(xml2.substring(0, 140)));
    expect(xml1, contains('<figure_captions>\nFigure 3:'));
    expect(
      xml1,
      contains('<term_definitions>\nKey-value memory bandwidth (KVMB)'),
    );
    expect(xml1, contains('[Previous]'));
    expect(xml1, contains('<target_passage style="academic">'));

    var sseCalls = 0;
    final sseHttp = MockClient.streaming((req, _) async {
      sseCalls++;
      final frames = <String>[
        'data: {"delta":"{\\"core_meaning\\":\\"将延迟反常归因于键值带宽饱和\\",\\"role_in_context\\":\\"承接前文对比，结合图 3 给出核心机理\\",\\"key_points\\":[{\\"span\\":\\"this discrepancy\\",\\"explanation\\":\\"指编码器降低方差与束搜索放大流量之间的反差\\"}]}"}\n\n',
        'data: {"usage":{"prompt_tokens":460,"prompt_cache_hit_tokens":384,"completion_tokens":52}}\n\n',
        'data: [DONE]\n\n',
      ];
      return http.StreamedResponse(
        Stream<List<int>>.fromIterable(frames.map(utf8.encode)),
        200,
        headers: const <String, String>{'content-type': 'text/event-stream'},
      );
    });

    final client = AiClient(
      vocabDao: db.vocabDao,
      httpClient: sseHttp,
      proxyUrl: 'https://proxy.example.com',
      appSecret: 'sec-1',
      fixedInstallId: '550e8400-e29b-41d4-a716-446655440000',
    );

    final snapshots =
        await client.streamPassageExplain(envelope: env1).toList();
    expect(snapshots, isNotEmpty);
    final last = snapshots.last;
    expect(last.isDone, isTrue);
    expect(last.fromCache, isFalse);
    expect(last.value.coreMeaning, contains('键值带宽饱和'));
    expect(last.value.keyPoints.single.span, 'this discrepancy');
    expect(last.usage?.promptCacheHitTokens, 384);
    expect(sseCalls, 1);

    // Second open on the same passage hits SQLite ai_cache with 0 HTTP requests!
    final cachedSnaps =
        await client.streamPassageExplain(envelope: env1).toList();
    expect(cachedSnaps.single.fromCache, isTrue);
    expect(cachedSnaps.single.value.keyPoints.single.span, 'this discrepancy');
    expect(sseCalls, 1);
  });
}
