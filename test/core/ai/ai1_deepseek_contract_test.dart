import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingfer/app/ai_status_strings.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/ai/ai_dev_channel.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/core/errors/app_error.dart';
import 'package:lingfer/features/importer/domain/pdf_page_layout.dart';
import 'package:lingfer/features/lexicon/domain/lexicon_models.dart';
import 'package:lingfer/features/reader/domain/parallel_translation_queue.dart';
import 'package:lingfer/features/reader/domain/reading_mode.dart';
import 'package:lingfer/features/reader/ui/connected_word_lookup_sheet.dart';
import 'package:lingfer/features/reader/ui/passage_comprehension_sheet.dart';
import 'package:lingfer/features/reader/ui/pdf_page_overlay_painter.dart';
import 'package:lingfer/features/reader/ui/reflow_paragraph_viewport.dart';

/// Isolated in-memory dev store for tests so tests never leak static cache across runs.
class _IsolatedTestDevStore extends DebugAiCredentialStore {
  const _IsolatedTestDevStore();

  @override
  Future<DevAiCredentials> readAll() async => const DevAiCredentials();
}

void main() {
  late Map<String, dynamic> sharedContract;

  setUpAll(() {
    sharedContract = jsonDecode(
      File('server/proxy/test/ai1_contract_cases.json').readAsStringSync(),
    ) as Map<String, dynamic>;
  });

  test(
    'AI1 shared client-proxy contract: river bank (河岸) vs bank loan (银行), 422 protocolMismatch with zero retries, missing config/sentence 0 HTTP calls, and all 6 tasks',
    () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      final bankCases =
          (sharedContract['bank_polysemy'] as List<dynamic>).cast<Map<String, dynamic>>();
      final legacy422 =
          sharedContract['legacy_422_error'] as Map<String, dynamic>;

      // 1. Missing configuration & missing sentence send ZERO HTTP requests
      var unconfiguredCalls = 0;
      final unconfiguredClient = AiClient(
        vocabDao: db.vocabDao,
        proxyUrl: '',
        appSecret: '',
        devStore: const _IsolatedTestDevStore(),
        httpClient: MockClient((_) async {
          unconfiguredCalls++;
          return http.Response('{}', 200);
        }),
      );
      final missingSentDiag = await unconfiguredClient.diagnoseLookupAvailability(
        sentence: '   ',
      );
      expect(missingSentDiag?.kind, LingferErrorKind.missingContextSentence);
      expect(missingSentDiag?.userMessage, LingferAiStatusStrings.missingSentence);

      final unconfDiag = await unconfiguredClient.diagnoseLookupAvailability(
        sentence: 'They sat on the river bank.',
      );
      expect(unconfDiag?.kind, LingferErrorKind.unconfiguredAi);
      expect(unconfDiag?.userMessage, LingferAiStatusStrings.unconfigured);
      await expectLater(
        () => unconfiguredClient.sense(
          word: 'bank',
          sentence: 'They sat on the river bank.',
        ),
        throwsA(
          isA<LingferError>()
              .having((e) => e.kind, 'kind', LingferErrorKind.unconfiguredAi),
        ),
      );
      expect(unconfiguredCalls, 0);

      // 2. HTTP 422 maps to `LingferErrorKind.protocolMismatch` without retrying a 2nd time!
      var calls422 = 0;
      final client422 = AiClient(
        vocabDao: db.vocabDao,
        proxyUrl: 'https://legacy-scf.example.com/proxy',
        appSecret: 'sec',
        fixedInstallId: '550e8400-e29b-41d4-a716-446655440000',
        devStore: const _IsolatedTestDevStore(),
        httpClient: MockClient((_) async {
          calls422++;
          return http.Response.bytes(
            utf8.encode(jsonEncode(legacy422['body'])),
            legacy422['status'] as int,
          );
        }),
      );
      await expectLater(
        () => client422.sense(
          word: 'bank',
          sentence: 'They sat on the river bank.',
        ),
        throwsA(
          isA<LingferError>()
              .having((e) => e.kind, 'kind', LingferErrorKind.protocolMismatch)
              .having((e) => e.kind.isRecoverableAiError, 'recoverable', isFalse),
        ),
      );
      expect(calls422, 1, reason: 'HTTP 422 must never waste a retry attempt');

      // 3. Shared polysemy contract (`river bank` -> 河岸, `bank loan` -> 银行) + translate + ocr_cleanup + paragraph_sense
      final observedRequests = <Map<String, dynamic>>[];
      final v2Client = AiClient(
        vocabDao: db.vocabDao,
        proxyUrl: 'https://api.lingfer.cn/v1/ai',
        appSecret: 'client-token-64',
        fixedInstallId: '550e8400-e29b-41d4-a716-446655440000',
        devStore: const _IsolatedTestDevStore(),
        httpClient: MockClient((req) async {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          observedRequests.add(body);
          final task = body['task'] as String?;
          if (task == 'sense') {
            final sent = (body['input'] as Map<String, dynamic>)['sentence'] as String;
            final match = bankCases.firstWhere(
              (c) => ((c['request'] as Map)['input'] as Map)['sentence'] == sent,
            );
            return http.Response.bytes(
              utf8.encode(jsonEncode(match['response'])),
              200,
            );
          }
          if (task == 'paragraph_sense') {
            return http.Response.bytes(
              utf8.encode(jsonEncode(<String, String>{'bank': '河岸'})),
              200,
            );
          }
          if (task == 'translate') {
            return http.Response.bytes(
              utf8.encode(jsonEncode(<String, String>{'translation_zh': '他们坐在河岸上。'})),
              200,
            );
          }
          if (task == 'ocr_cleanup') {
            return http.Response.bytes(
              utf8.encode(
                jsonEncode(<String, String>{'text': 'They sat on the river bank.'}),
              ),
              200,
            );
          }
          return http.Response('{}', 400);
        }),
      );
      v2Client.allowAliyunForSession(true);

      final riverRes = await v2Client.sense(
        word: 'bank',
        sentence: 'They sat on the river bank.',
      );
      final loanRes = await v2Client.sense(
        word: 'bank',
        sentence: 'She applied for a bank loan.',
      );
      expect(riverRes.senseZh, '河岸');
      expect(loanRes.senseZh, '银行');
      expect(observedRequests[0], equals(bankCases[0]['request']));
      expect(observedRequests[1], equals(bankCases[1]['request']));

      final batchRes = await v2Client.paragraphSense(
        paragraph: 'They sat on the river bank.',
        words: const <String>['bank'],
      );
      expect(batchRes['bank'], '河岸');
      expect(
        await v2Client.translate(text: 'They sat on the river bank.'),
        '他们坐在河岸上。',
      );
      expect(
        await v2Client.cleanupOcr(text: 'They sat on the riv-\ner bank.'),
        'They sat on the river bank.',
      );

      // 4. Revoking Aliyun consent immediately stops `ParallelTranslationQueue` pending items
      v2Client.allowAliyunForSession(false);
      final countBeforeQueue = observedRequests.length;
      final queue = ParallelTranslationQueue(aiClient: v2Client);
      final txMap = <String, ParagraphTxState>{};
      queue.enqueueVisible(
        <Paragraph>[
          const Paragraph(
            id: 'pq-1',
            bookId: 'b1',
            chapterId: 'c1',
            index: 0,
            content: 'Uncached paragraph 1 after revocation.',
          ),
          const Paragraph(
            id: 'pq-2',
            bookId: 'b1',
            chapterId: 'c1',
            index: 1,
            content: 'Uncached paragraph 2 after revocation.',
          ),
        ],
        targetMap: txMap,
        onChanged: () {},
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(observedRequests.length, countBeforeQueue);
      queue.dispose();
    },
  );

  testWidgets(
    'AI1 streaming integrity: truncated SSE without [DONE] is never cached or reused across tab switches, shows retry, and completes cleanly on retry',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(() => tester.runAsync(db.close));

      final compContract =
          sharedContract['river_bank_comprehension'] as Map<String, dynamic>;
      final validTxFrames =
          (compContract['contextual_translate_sse'] as List<dynamic>).cast<String>();
      final validGuideFrames =
          (compContract['passage_explain_sse'] as List<dynamic>).cast<String>();

      var txStreamShouldTruncate = true;
      var txStreamAttempts = 0;
      final sseHttp = MockClient.streaming((req, bodyStream) async {
        final rawReqBody = await bodyStream.bytesToString();
        final body = jsonDecode(rawReqBody) as Map<String, dynamic>;
        final task = body['task'] as String;
        if (task == 'contextual_translate') {
          txStreamAttempts++;
          if (txStreamShouldTruncate) {
            // Stream truncates mid-sentence WITHOUT `data: [DONE]`!
            final truncated = <String>[validTxFrames.first];
            return http.StreamedResponse(
              Stream<List<int>>.fromIterable(truncated.map(utf8.encode)),
              200,
              headers: const <String, String>{'content-type': 'text/event-stream'},
            );
          }
          return http.StreamedResponse(
            Stream<List<int>>.fromIterable(validTxFrames.map(utf8.encode)),
            200,
            headers: const <String, String>{'content-type': 'text/event-stream'},
          );
        }
        return http.StreamedResponse(
          Stream<List<int>>.fromIterable(validGuideFrames.map(utf8.encode)),
          200,
          headers: const <String, String>{'content-type': 'text/event-stream'},
        );
      });

      final ai = AiClient(
        vocabDao: db.vocabDao,
        httpClient: sseHttp,
        proxyUrl: 'https://proxy.example.com/v1/ai',
        appSecret: 'sec',
        fixedInstallId: '550e8400-e29b-41d4-a716-446655440000',
        devStore: const _IsolatedTestDevStore(),
      );

      final now = DateTime(2026, 12, 23);
      final book = Book(
        id: 'b-bank',
        title: 'River Stories',
        author: 'Author',
        sourceType: 'txt',
        filePath: '/tmp/river.txt',
        addedAt: now,
        progressPercent: 0,
      );
      const chapter = Chapter(
        id: 'c-bank',
        bookId: 'b-bank',
        index: 0,
        title: 'Chapter 1',
      );
      await db.into(db.books).insert(book);
      await db.into(db.chapters).insert(chapter);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            aiClientProvider.overrideWithValue(ai),
          ],
          child: MaterialApp(
            theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.light),
            home: Scaffold(
              body: PassageComprehensionSheet(
                book: book,
                chapters: const <Chapter>[chapter],
                selectedText: 'They sat on the river bank.',
                readingMode: ReadingMode.reading,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      // Attempt 1 failed mid-stream: half-sentence "他们坐在" MUST NOT be shown as a finished result!
      expect(txStreamAttempts, 1);
      expect(find.text('他们坐在'), findsNothing);
      expect(find.text(LingferAiStatusStrings.streamInterrupted), findsOneWidget);
      expect(find.text(LingferStrings.retry), findsOneWidget);
      expect(
        await tester.runAsync(() => db.select(db.aiCache).get()),
        isEmpty,
        reason: 'Truncated SSE stream must never be cached in SQLite ai_cache',
      );

      // Switch to 导读 tab (succeeds) and back to 译文 -> still shows error + retry (never reuses truncated partial)
      await tester.tap(find.text(LingferStrings.aiPassageGuide));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(compContract['expected_core_meaning'] as String),
        findsOneWidget,
      );

      await tester.tap(find.text(LingferStrings.passageTranslationTab));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
      expect(find.text('他们坐在'), findsNothing);
      expect(find.text(LingferStrings.retry), findsOneWidget);

      expect(txStreamAttempts, 1, reason: 'Changing tabs never retries a failed request.');

      // Upstream recovers -> tap 重试 -> streams to [DONE], renders full translation, and caches!
      txStreamShouldTruncate = false;
      await tester.tap(find.text(LingferStrings.retry));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
      expect(txStreamAttempts, 2);
      expect(
        find.text(compContract['expected_translation_zh'] as String),
        findsOneWidget,
      );
      final cachedRows = await tester.runAsync(() => db.select(db.aiCache).get());
      expect(cachedRows?.length, 2);
    },
  );

  testWidgets(
    'AI1 Study mode ConnectedWordLookupSheet displays both dictionary and contextual sense immediately, offers offline retry, and scanned PDF shows no-text-layer box-select hint',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(() => tester.runAsync(db.close));

      var offlineMode = true;
      final flakyHttp = MockClient((_) async {
        if (offlineMode) {
          throw const SocketException('Network unreachable');
        }
        return http.Response.bytes(
          utf8.encode(
            jsonEncode(<String, String>{
              'sense_zh': '河岸',
              'pos': 'n.',
              'note': '此处与 river 搭配指河岸',
            }),
          ),
          200,
        );
      });

      final ai = AiClient(
        vocabDao: db.vocabDao,
        httpClient: flakyHttp,
        proxyUrl: 'https://proxy.example.com/v1/ai',
        appSecret: 'sec',
        fixedInstallId: '550e8400-e29b-41d4-a716-446655440000',
        devStore: const _IsolatedTestDevStore(),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            aiClientProvider.overrideWithValue(ai),
          ],
          child: MaterialApp(
            theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.light),
            home: Scaffold(
              body: ConnectedWordLookupSheet(
                bookId: 'b-study',
                readingMode: ReadingMode.study,
                initiallySaved: false,
                onMarkedKnown: () {},
                contextInfo: const TappedWordContext(
                  surface: 'bank',
                  lemma: 'bank',
                  sentence: 'They sat on the river bank.',
                  paragraphId: 'p-1',
                  entry: LexiconEntry(
                    word: 'bank',
                    phonetic: 'bæŋk',
                    level: 2,
                    frq: 600,
                    shortZh: '银行；岸',
                    fullZh: 'n. 银行；河岸；堤',
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      // In Study mode, BOTH local dictionary sense AND contextual section are immediately visible without extra taps!
      expect(find.text('n. 银行；河岸；堤'), findsOneWidget);
      expect(find.text(LingferAiStatusStrings.offline), findsOneWidget);
      expect(find.byKey(const Key('word_lookup_ai_retry')), findsOneWidget);

      // Network recovers -> tap `重试` -> contextual sense updates to `n. 河岸`!
      offlineMode = false;
      await tester.tap(find.byKey(const Key('word_lookup_ai_retry')));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
      expect(find.text('n. 河岸'), findsOneWidget);

      // Scanned PDF page with no text layer (`words: const []`) shows explicit hint and arms box-select on tap
      await tester.pumpWidget(
        MaterialApp(
          theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.light),
          home: Scaffold(
            body: SizedBox(
              width: 360,
              height: 520,
              child: PdfInteractivePageSurface(
                pageIndex: 0,
                totalPages: 1,
                pageSize: const Size(360, 520),
                visibleLeftInPage: 0,
                visibleTopInPage: 0,
                visibleWidth: 360,
                pngBytes: null,
                layout: const PdfPageLayoutData(
                  pageIndex: 0,
                  pageText: '',
                  words: <PdfWordBox>[],
                ),
                overlays: const [],
                selectedWordIndex: null,
                onSelectionDragChanged: (_) {},
                onActiveSelectionChanged: (_, _) {},
                onDoubleTapLocal: (_) {},
                onTapLocal: (_, _) {},
                onPassageSelected: (_, {required openGuideTab}) {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('pdf_no_text_layer_hint')), findsOneWidget);

      await tester.tap(find.byKey(const Key('pdf_no_text_layer_hint')));
      await tester.pump();
      expect(find.textContaining(LingferStrings.boxSelectArmedHint), findsOneWidget);
    },
  );
}
