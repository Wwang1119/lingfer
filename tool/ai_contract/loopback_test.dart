import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/errors/app_error.dart';
import 'package:lingfer/features/reader/domain/book_context_envelope.dart';

void main() {
  test(
    'A custom URL in build defines cannot bypass explicit consent',
    () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final ai = AiClient(vocabDao: db.vocabDao, fixedInstallId: 'fixture');
      addTearDown(ai.dispose);
      expect(ai.canConfigureDeveloperProxy, isFalse);
      ai.allowAliyunForSession(true);
      expect(ai.isConfigured, isFalse);
      await expectLater(
        ai.translate(text: 'Do not send'),
        throwsA(
          isA<LingferError>().having(
            (error) => error.kind,
            'kind',
            LingferErrorKind.unconfiguredAi,
          ),
        ),
      );
    },
  );

  test(
    'Flutter client through the production proxy code with a local model fixture',
    () async {
      const port = int.fromEnvironment('LOOPBACK_PORT');
      expect(port, greaterThan(0), reason: 'Run node tool/ai_contract/run.js');
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final ai = AiClient(
        vocabDao: db.vocabDao,
        proxyUrl: 'http://127.0.0.1:$port/v1/ai',
        appSecret: 'loopback-only',
        fixedInstallId: '550e8400-e29b-41d4-a716-446655440000',
      );
      addTearDown(ai.dispose);
      const river = 'They sat on the river bank.';
      const loan = 'She applied for a bank loan.';
      const text = '他们坐在河岸上。';
      const context = BookContextEnvelope(
        bookId: 'never-send-this-book-id',
        bookPrefix: 'A book',
        chapterPath: 'Introduction',
        targetPassage: river,
        style: ComprehensionGuideStyle.literary,
      );
      for (final cached in [false, true]) {
        expect((await ai.sense(word: 'bank', sentence: river)).senseZh, '河岸');
        expect((await ai.sense(word: 'bank', sentence: loan)).senseZh, '银行');
        expect(await ai.paragraphSense(paragraph: river, words: ['bank']), {
          'bank': '河岸',
        });
        expect(await ai.translate(text: river), text);
        expect(
          await ai.cleanupOcr(text: 'They sat on the riv-\ner bank.'),
          river,
        );
        final tx = await ai
            .streamContextualTranslate(envelope: context)
            .toList();
        expect(tx.last.isDone, isTrue);
        expect(tx.last.fromCache, cached);
        expect(tx.last.value, text);
        if (!cached) {
          expect(tx.first.isDone, isFalse);
          expect(tx.first.value, '他们坐在');
          expect(tx.last.usage?.promptCacheHitTokens, 64);
        }
        final guide = await ai.streamPassageExplain(envelope: context).last;
        expect(guide.isDone, isTrue);
        expect(guide.fromCache, cached);
        expect(guide.value.coreMeaning, '描写人物在河岸边席地而坐的场景。');
      }
      expect(await db.select(db.aiCache).get(), hasLength(7));
    },
  );
}
