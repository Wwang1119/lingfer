import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/errors/app_error.dart';
import 'package:lingfer/features/importer/data/import_service.dart';
import 'package:lingfer/features/importer/data/scan_import_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late AiClient ai;
  final calls = <String>[];
  AiClient build([http.Client? client]) => AiClient(
    vocabDao: db.vocabDao,
    proxyUrl: 'https://api.lingfer.cn/v1/ai',
    appSecret: 'fixture',
    httpClient:
        client ??
        MockClient((request) async {
          final raw = jsonDecode(request.body) as Map;
          calls.add(raw['input']['text'] as String);
          return http.Response('{"text":"Clean result"}', 200);
        }),
  );

  ScanImportService scanner({String lang = 'en', OcrPageExtractor? read}) =>
      ScanImportService(
        importService: ImportService(booksDao: db.booksDao),
        booksDao: db.booksDao,
        readerDao: db.readerDao,
        aiClient: ai,
        languageCode: lang,
        ocrExtractor: read,
      );

  Future<List<String>> saved(String id) async =>
      (await db.readerDao.rangeForBook(
        id,
        0,
        100,
      )).map((paragraph) => paragraph.content).toList();

  Future<String> create() async => (await scanner(
    read: (p) async => p,
  ).importImagesAsBook(imagePaths: const ['First page'], title: 'Original'))!;

  setUp(() {
    db = AppDatabase.inMemory();
    calls.clear();
    ai = build();
  });
  tearDown(() async {
    ai.dispose();
    await db.close();
  });

  for (final lang in ['zh', 'ja', 'eu', 'en']) {
    test(
      '$lang uses the selected local recognizer, only English uses English cleanup',
      () async {
        const channel = MethodChannel('lingfer/vision_ocr');
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        final languages = <String>[];
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
        messenger.setMockMethodCallHandler(channel, (call) async {
          languages.add(call.arguments['language'] as String);
          return switch (lang) {
            'zh' => '原文的第\n一段。\n\n第二段。',
            'ja' => '日本\n語の本文。',
            'eu' => 'Un\nexemple.',
            _ => 'Raw text',
          };
        });
        ai.allowAliyunForSession(true);
        final id = await scanner(
          lang: lang,
        ).importImagesAsBook(imagePaths: const ['fixture.png'], title: 'Book');
        expect(languages, [lang]);
        expect(calls, lang == 'en' ? ['Raw text'] : isEmpty);
        expect(await saved(id!), switch (lang) {
          'zh' => ['原文的第一段。', '第二段。'],
          'ja' => ['日本語の本文。'],
          'eu' => ['Un exemple.'],
          _ => ['Clean result'],
        });
      },
    );
  }

  test(
    'a local batch never begins sending remaining pages midway through a scan',
    () async {
      final service = scanner(
        read: (p) async {
          ai.allowAliyunForSession(true);
          return p;
        },
      );
      final id = await service.importImagesAsBook(
        imagePaths: const ['One', 'Two'],
        title: 'Offline',
      );
      expect(calls, isEmpty);
      expect(await saved(id!), ['One', 'Two']);
    },
  );

  test(
    'missing images require a decision before storing readable pages and preserve order',
    () async {
      final service = scanner(read: (p) async => p);
      const paths = ['First', '', 'Third'];
      final declined = await service.importImagesAsBook(
        imagePaths: paths,
        title: 'Draft',
        confirmPartial: (missing, readable) async {
          expect(missing, [2]);
          expect(readable, 2);
          return false;
        },
      );
      expect(declined, isNull);
      expect(await db.booksDao.getAllBooks(), isEmpty);
      final id = await service.importImagesAsBook(
        imagePaths: paths,
        title: 'Draft',
        confirmPartial: (_, _) async => true,
      );
      await service.appendPages(bookId: id!, imagePaths: const ['Fourth']);
      expect(
        (await db.readerDao.getChaptersForBook(id)).map((ch) => ch.title),
        ['Page 1', 'Page 3', 'Page 4'],
      );
      expect(await saved(id), ['First', 'Third', 'Fourth']);
      await expectLater(
        service.appendPages(bookId: id, imagePaths: const [' ']),
        throwsA(
          isA<LingferError>().having(
            (error) => error.userMessage,
            'empty',
            LingferShelfStrings.noScanText,
          ),
        ),
      );
    },
  );

  test(
    'starting cleanup after preview or re-enabling before retry does not authorize this batch',
    () async {
      final service = scanner(read: (path) async => path);
      final token = ScanCancelToken(preview: ai);
      ai.allowAliyunForSession(true);
      final bookId = await service.importImagesAsBook(
        imagePaths: const ['Offline'],
        title: 'Offline',
        cancelToken: token,
      );
      final live = ScanCancelToken(preview: ai);
      ai.allowAliyunForSession(false);
      ai.allowAliyunForSession(true);
      await service.appendPages(
        bookId: bookId!,
        imagePaths: const ['Still local'],
        cancelToken: live,
      );
      expect(calls, isEmpty);
      expect(await saved(bookId), ['Offline', 'Still local']);
    },
  );

  test(
    'a corrupt image needs explicit skip, a failed batch keeps the native reason',
    () async {
      const failure = LingferError(
        kind: LingferErrorKind.ocrUnavailable,
        userMessage: 'recognition failed',
      );
      final service = scanner(
        read: (path) async {
          if (path == 'broken') throw failure;
          return path;
        },
      );
      final completed = <int>[];
      final bookId = await service.importImagesAsBook(
        imagePaths: const ['First', 'broken', 'Last'],
        title: 'Partial',
        onProgress: (done, _) => completed.add(done),
        confirmPartial: (missing, readable) async {
          expect(missing, [2]);
          expect(readable, 2);
          return true;
        },
      );
      expect(completed, [1, 2, 3]);
      expect(await saved(bookId!), ['First', 'Last']);
      await expectLater(
        service.appendPages(bookId: bookId, imagePaths: const ['broken']),
        throwsA(same(failure)),
      );
      expect(await saved(bookId), ['First', 'Last']);
    },
  );

  test(
    'concurrent appends never overwrite a page, a rename, or a reading anchor',
    () async {
      final id = await create();
      final old = (await db.booksDao.getBookById(id))!;
      final both = Completer<void>();
      var n = 0;
      final service = scanner(
        read: (p) async {
          if (++n == 2) {
            await db.booksDao.updateBookMetadata(
              bookId: id,
              title: 'Changed',
              author: 'A',
            );
            both.complete();
          }
          await both.future;
          return p;
        },
      );
      await db.booksDao.updateReadingProgress(
        bookId: id,
        paragraphId: old.progressParagraphId!,
        progressPercent: .4,
        openedAt: DateTime(2026, 10, 1),
        textOffset: 3,
      );
      final results = await Future.wait([
        for (final p in ['A', 'B'])
          service.appendPages(bookId: id, imagePaths: [p]),
      ]);
      expect(results.map((r) => r!.firstParagraphId).toSet(), hasLength(2));
      expect(await saved(id), unorderedEquals(['First page', 'A', 'B']));
      final after = (await db.booksDao.getBookById(id))!;
      expect(after.progressParagraphId, old.progressParagraphId);
      expect(after.progressOffset, 3);
      expect(after.title, 'Changed');
      expect(after.author, 'A');
      expect((await db.readerDao.getChaptersForBook(id)).map((c) => c.index), [
        0,
        1,
        2,
      ]);
    },
  );

  test(
    'cancellation stops a silent cleanup and stores neither text nor an unfinished book',
    () async {
      ai.dispose();
      final listening = Completer<void>();
      final body = StreamController<List<int>>(onListen: listening.complete);
      ai = build(
        MockClient.streaming((req, bytes) async {
          await bytes.drain<void>();
          return http.StreamedResponse(body.stream, 200);
        }),
      )..allowAliyunForSession(true);
      final token = ScanCancelToken();
      final result = scanner(read: (p) async => p).importImagesAsBook(
        imagePaths: const ['One', 'Two'],
        title: 'Cancelled',
        cancelToken: token,
      );
      await listening.future.timeout(const Duration(seconds: 2));
      token.cancel();
      expect(await result.timeout(const Duration(seconds: 2)), isNull);
      expect(body.hasListener, isFalse);
      expect(await db.booksDao.getAllBooks(), isEmpty);
      expect(await db.select(db.aiCache).get(), isEmpty);
      await body.close();
    },
  );

  test(
    'deleting a book during recognition cannot recreate it or orphan new pages',
    () async {
      final id = await create();
      final service = scanner(
        read: (path) async {
          await db.booksDao.deleteBookCascade(id);
          return 'New page';
        },
      );
      expect(
        await service.appendPages(bookId: id, imagePaths: const ['A']),
        isNull,
      );
      expect(await db.booksDao.getBookById(id), isNull);
      expect(await saved(id), isEmpty);
      expect(await db.readerDao.getChaptersForBook(id), isEmpty);
    },
  );

  test('a failed paragraph insert also rolls back the new chapter', () async {
    final id = await create();
    await db.customStatement(
      "CREATE TRIGGER fail_append BEFORE INSERT ON paragraphs BEGIN SELECT RAISE(ABORT,'full'); END;",
    );
    final service = scanner(read: (p) async => p);
    await expectLater(
      service.appendPages(bookId: id, imagePaths: const ['Second']),
      throwsA(anything),
    );
    expect(await db.readerDao.getChaptersForBook(id), hasLength(1));
    expect(await saved(id), ['First page']);
  });
  test(
    'Explicit 1.2.9 recovery is always offline, preserves gaps, deduplicates and keeps the old copy intact',
    () async {
      final prior = await create();
      ai.allowAliyunForSession(true);
      final service = scanner(
        read: (path) async => path == 'blank' ? '' : path,
      );
      Future<String?> recover({bool accept = true}) =>
          service.recoverLegacyScan(
            title: 'Original · 恢复副本',
            imagePaths: const ['one', 'blank', 'eight'],
            legacyPageNumbers: const [1, 5, 8],
            confirmPartial: (missing, count) async {
              expect(missing, [5]);
              expect(count, 2);
              return accept;
            },
          );
      expect(await recover(accept: false), isNull);
      expect(await db.booksDao.getAllBooks(), hasLength(1));
      final id = (await recover())!;
      expect(await recover(), id);
      expect(await db.booksDao.getAllBooks(), hasLength(2));
      expect(id, isNot(prior));
      expect(await saved(prior), ['First page']);
      expect(await saved(id), ['one', 'eight']);
      expect((await db.readerDao.getChaptersForBook(id)).map((c) => c.title), [
        'Page 1',
        'Page 8',
      ]);
      expect(calls, isEmpty);
      ai.allowAliyunForSession(false);
      await service.appendPages(bookId: id, imagePaths: const ['nine']);
      expect((await db.readerDao.getChaptersForBook(id)).last.title, 'Page 9');
    },
  );

  test(
    'Mismatched page labels are rejected before decoding any original',
    () async {
      final service = scanner(read: (_) async => fail('Unexpected OCR'));
      for (final invalid in [
        [1],
        [1, 1],
        [0, 2],
        [7, 4],
        <int>[],
      ]) {
        await expectLater(
          service.recoverLegacyScan(
            imagePaths: const ['one', 'two'],
            title: 'copy',
            legacyPageNumbers: invalid,
          ),
          throwsArgumentError,
        );
      }
      expect(await db.booksDao.getAllBooks(), isEmpty);
      expect(calls, isEmpty);
    },
  );
}
