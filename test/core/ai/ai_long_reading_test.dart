import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/errors/app_error.dart';
import 'package:lingfer/features/reader/domain/book_context_envelope.dart';

BookContextEnvelope envelope(String target) => BookContextEnvelope(
  bookId: 'book',
  bookPrefix: 'Opening',
  chapterPath: 'Chapter',
  targetPassage: target,
  style: ComprehensionGuideStyle.literary,
);

void main() {
  late AppDatabase db;
  late AiClient ai;
  final calls = <Map<String, dynamic>>[];
  final blocked = throwsA(
    isA<LingferError>().having(
      (e) => e.kind,
      'consent',
      LingferErrorKind.unconfiguredAi,
    ),
  );

  Future<http.Response> response(http.Request req) async {
    final body = jsonDecode(req.body) as Map<String, dynamic>;
    final input = body['input'] as Map<String, dynamic>;
    calls.add(input);
    final n = calls.length;
    if (body['stream'] == true) {
      final delta = jsonEncode({
        'delta': jsonEncode({'translation_zh': 'segment$n'}),
      });
      return http.Response('data: $delta\n\ndata: [DONE]\n\n', 200);
    }
    if (body['task'] == 'paragraph_sense') {
      return http.Response(
        jsonEncode({for (final w in input['words']) w: 'sense'}),
        200,
      );
    }
    return http.Response(
      jsonEncode({
        'translation_zh': 'segment$n',
        'text': 'segment$n',
        'sense_zh': 'segment$n',
      }),
      200,
    );
  }

  AiClient build([Future<http.Response> Function(http.Request)? handler]) =>
      AiClient(
        vocabDao: db.vocabDao,
        proxyUrl: 'https://api.lingfer.cn/v1/ai',
        appSecret: 'fixture',
        fixedInstallId: 'test-only',
        httpClient: MockClient(handler ?? response),
      )..allowAliyunForSession(true);

  setUp(() {
    db = AppDatabase.inMemory();
    calls.clear();
    ai = build();
  });
  tearDown(() => db.close());

  test(
    'translation and OCR include every grapheme and cache only complete chunks',
    () async {
      for (final limit in [2000, 6000]) {
        calls.clear();
        final raw = '${'a' * (limit - 1)}🚣🏻‍♀️${'e\u0301' * limit}終';
        Future<String> run() =>
            limit == 2000 ? ai.translate(text: raw) : ai.cleanupOcr(text: raw);
        final result = await run();
        final chunks = calls.map((call) => call['text'] as String).toList();
        expect(chunks.length, greaterThan(1));
        expect(chunks.every((c) => c.length <= limit), isTrue);
        expect(chunks.join(), raw);
        expect(chunks.any((c) => c.contains('🚣🏻‍♀️')), isTrue);
        expect(result, endsWith('segment${chunks.length}'));
        expect(await run(), result);
        expect(calls, hasLength(chunks.length));
      }
    },
  );

  test(
    'contextual translation ends only after all parts, cached rerun is complete',
    () async {
      final raw = List.generate(
        240,
        (i) => 'They crossed the river at post $i.',
      ).join(' ');
      final events = await ai
          .streamContextualTranslate(envelope: envelope(raw))
          .toList();
      expect(calls.length, greaterThan(1));
      expect(
        calls.every((i) => (i['targetPassage'] as String).length <= 3600),
        isTrue,
      );
      expect(calls.map((i) => i['targetPassage']).join(' '), raw);
      expect(events.where((e) => e.isDone), hasLength(1));
      expect(events.last.value, contains('segment1'));
      expect(events.last.value, endsWith('segment${calls.length}'));
      ai.allowAliyunForSession(false);
      final cached = await ai
          .streamContextualTranslate(envelope: envelope(raw))
          .last;
      expect(cached.fromCache, isTrue);
      expect(cached.value, events.last.value);
    },
  );

  test(
    'single sense and paragraph batches include the target after a long preamble',
    () async {
      final sentence =
          '${'A long paragraph, ' * 180}She applied for a bank loan.';
      await ai.sense(word: 'bank', sentence: sentence);
      expect(
        (calls.single['sentence'] as String).length,
        lessThanOrEqualTo(1200),
      );
      expect(calls.single['sentence'], contains('bank loan'));
      calls.clear();
      await ai.paragraphSense(paragraph: sentence, words: ['bank']);
      expect(calls.single['paragraph'], contains('bank loan'));
      expect(
        (calls.single['paragraph'] as String).length,
        lessThanOrEqualTo(2400),
      );
    },
  );

  test(
    'a late successful JSON after revoke and re-enable does not reach cache',
    () async {
      final started = Completer<void>(), finish = Completer<void>();
      ai = build((req) async {
        started.complete();
        await finish.future;
        return response(req);
      });
      final result = ai.translate(text: 'withdraw');
      await started.future;
      ai.allowAliyunForSession(false);
      ai.allowAliyunForSession(true);
      finish.complete();
      await expectLater(result, blocked);
      ai.allowAliyunForSession(false);
      await expectLater(ai.translate(text: 'withdraw'), blocked);
    },
  );

  test(
    'DONE completes and caches without waiting for the transport to close',
    () async {
      final closed = Completer<void>();
      final events = StreamController<List<int>>(onCancel: () => closed.future);
      addTearDown(() {
        if (!closed.isCompleted) closed.complete();
      });
      final api = AiClient(
        vocabDao: db.vocabDao,
        proxyUrl: 'https://proxy.example.com',
        appSecret: 'test',
        httpClient: MockClient.streaming((request, body) async {
          await body.drain<void>();
          return http.StreamedResponse(events.stream, 200);
        }),
      );
      final frame = jsonEncode({
        'delta': jsonEncode({'translation_zh': 'never wait'}),
      });
      events.add(utf8.encode('data: $frame\n\ndata: [DONE]\n\n'));
      final finalResult = await api
          .streamContextualTranslate(envelope: envelope('long socket'))
          .last
          .timeout(const Duration(seconds: 2));
      expect(finalResult.isDone, isTrue);
      expect(finalResult.value, 'never wait');
      expect((await db.select(db.aiCache).get()).length, 1);
      closed.complete();
      await events.close();
    },
  );

  for (final streaming in [true, false]) {
    test(
      'revoke cancels silent body immediately (streaming $streaming)',
      () async {
        final listening = Completer<void>();
        final stalled = StreamController<List<int>>(
          onListen: listening.complete,
        );
        ai = AiClient(
          vocabDao: db.vocabDao,
          proxyUrl: 'https://api.lingfer.cn/v1/ai',
          appSecret: 'fixture',
          httpClient: MockClient.streaming((req, body) async {
            await body.drain<void>();
            return http.StreamedResponse(stalled.stream, 200);
          }),
        )..allowAliyunForSession(true);
        final result = streaming
            ? ai.streamContextualTranslate(envelope: envelope('silent')).last
            : ai.translate(text: 'silent');
        await listening.future;
        ai.allowAliyunForSession(false);
        await expectLater(result.timeout(const Duration(seconds: 2)), blocked);
        expect(stalled.hasListener, isFalse);
        expect(await db.select(db.aiCache).get(), isEmpty);
        await stalled.close();
        ai.dispose();
      },
    );
  }

  test(
    'dismissed stream releases the wait for headers and drains a late response',
    () async {
      final sent = Completer<void>();
      final late = Completer<http.StreamedResponse>();
      final detached = Completer<void>();
      final source = StreamController<List<int>>(onCancel: detached.complete);
      ai = AiClient(
        vocabDao: db.vocabDao,
        proxyUrl: 'https://proxy.example.com',
        appSecret: 'fixture',
        httpClient: MockClient.streaming((request, body) async {
          await body.drain<void>();
          sent.complete();
          return late.future;
        }),
      );
      final stop = AiCancellation();
      final result = ai
          .streamContextualTranslate(
            envelope: envelope('dismiss'),
            cancellation: stop,
          )
          .toList();
      await sent.future;
      stop.cancel();
      expect(await result.timeout(const Duration(seconds: 2)), isEmpty);
      late.complete(http.StreamedResponse(source.stream, 200));
      await detached.future.timeout(const Duration(seconds: 2));
      expect(await db.select(db.aiCache).get(), isEmpty);
      await source.close();
      ai.dispose();
    },
  );

  test(
    'a model length stop cannot mark even valid-looking JSON as complete',
    () async {
      ai = build((request) async {
        final frame = jsonEncode({
          'choices': [
            {
              'finish_reason': 'length',
              'delta': {'content': '{"translation_zh":"half"}'},
            },
          ],
        });
        return http.Response('data: $frame\n\ndata: [DONE]\n\n', 200);
      });
      await expectLater(
        ai.streamContextualTranslate(envelope: envelope('cut')).drain<void>(),
        throwsA(isA<LingferError>()),
      );
      expect(await db.select(db.aiCache).get(), isEmpty);
    },
  );

  test(
    'SSE arriving after revoke cannot update or populate the cache',
    () async {
      ai = build((req) async {
        ai.allowAliyunForSession(false);
        return response(req);
      });
      Future<void> stream() =>
          ai.streamContextualTranslate(envelope: envelope('late')).drain();
      await expectLater(stream(), blocked);
      await expectLater(stream(), blocked);
      expect(calls, hasLength(1));
    },
  );
}
