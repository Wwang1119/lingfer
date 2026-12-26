import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/features/reader/domain/parallel_translation_queue.dart';
import 'package:lingfer/features/reader/domain/paragraph_translation.dart';

void main() {
  late AppDatabase db;
  late AiClient api;
  late ParallelTranslationQueue queue;
  late Map<String, Completer<http.Response>> pending;
  late Map<String, ParagraphTxState> target;
  int peak = 0, active = 0;
  setUp(() {
    db = AppDatabase.inMemory();
    pending = {};
    target = {};
    peak = active = 0;
    api = AiClient(
      vocabDao: db.vocabDao,
      appSecret: 'dummy',
      proxyUrl: 'https://api.lingfer.cn/v1/ai',
      httpClient: MockClient((req) async {
        final text = jsonDecode(req.body)['input']['text'] as String;
        active++;
        if (active > peak) peak = active;
        final completer = pending[text] = Completer<http.Response>();
        final response = await completer.future;
        active--;
        return response;
      }),
    )..allowAliyunForSession(true);
    queue = ParallelTranslationQueue(aiClient: api);
  });
  tearDown(() async {
    queue.dispose();
    api.dispose();
    await db.close();
  });

  Future<void> tick() => Future<void>.delayed(Duration.zero);
  Future<void> enqueue(List<int> indices) async {
    queue.enqueueVisible(
      [
        for (final i in indices)
          Paragraph(
            id: '$i',
            index: i,
            chapterId: 'c',
            bookId: 'b',
            content: 'Paragraph $i',
          ),
      ],
      targetMap: target,
      onChanged: () {},
    );
    await tick();
  }

  Future<void> finish(int i) async {
    pending['Paragraph $i']!.complete(
      http.Response('{"translation_zh":"done$i"}', 200),
    );
    await tick();
  }

  test(
    'the latest viewport replaces pending work without exceeding two concurrent translations',
    () async {
      await enqueue([1, 2, 3, 4]);
      expect(active, 2);
      await enqueue([5, 6]);
      await finish(2);
      await finish(1);
      expect(
        pending.keys,
        unorderedEquals([
          'Paragraph 1',
          'Paragraph 2',
          'Paragraph 5',
          'Paragraph 6',
        ]),
      );
      expect(target.keys, unorderedEquals(['5', '6']));
      await finish(6);
      await finish(5);
      expect(peak, 2);
      expect(target['5']?.text, 'done5');
      expect(target['6']?.text, 'done6');
    },
  );
  test(
    'a collapsed block and a manual retry cannot be overwritten by older responses',
    () async {
      await enqueue([1, 2]);
      queue.collapse('1');
      target['2'] = const ParagraphTxState(text: 'manual');
      await finish(1);
      await finish(2);
      await enqueue([1, 2]);
      expect(active, 0);
      expect(target.containsKey('1'), isFalse);
      expect(target['2']?.text, 'manual');
    },
  );
  test(
    'revocation cancels both pending and in-flight work and leaves cache empty',
    () async {
      await enqueue([1, 2, 3, 4]);
      api.allowAliyunForSession(false);
      await finish(1);
      await finish(2);
      expect(target, isEmpty);
      expect(await db.select(db.aiCache).get(), isEmpty);
      expect(pending.length, 2);
      await enqueue([3, 4, 5, 6]);
      expect(target, hasLength(1));
      expect(target.values.single.requiresConsent, isTrue);
      expect(pending.length, 2);
    },
  );
}
