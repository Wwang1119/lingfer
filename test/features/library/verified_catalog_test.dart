import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingfer/core/books/catalog_editions.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/core/errors/app_error.dart';
import 'package:lingfer/features/importer/data/import_service.dart';
import 'package:lingfer/features/importer/domain/parsed_document.dart';
import 'package:lingfer/features/lexicon/data/lexicon_repository.dart';
import 'package:lingfer/features/library/data/booklist_repository.dart';
import 'package:lingfer/features/library/ui/booklist_sheet.dart';
import 'package:lingfer/features/reader/ui/glossed_paragraph_text.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late Directory dir;
  late ImportService service;
  late List<BooklistItem> catalog;
  setUp(() async {
    db = AppDatabase.inMemory();
    dir = await Directory.systemTemp.createTemp('b1_verified_');
    service = ImportService(
      booksDao: db.booksDao,
      storageDirProvider: () async => dir,
    );
    final repository = BooklistRepository(importService: service);
    catalog = await repository.loadCatalog();
    repository.dispose();
  });
  tearDown(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  test(
    'B1 searches both author names and titles, ignores punctuation, separates translations and samples',
    () {
      final alice = catalog.firstWhere((b) => b.matches('爱丽丝'));
      expect(alice.matches("aLiCe's"), isTrue);
      expect(alice.matches('卡罗尔'), isTrue);
      expect(alice.matches('CARROLL'), isTrue);
      expect(alice.chapterCount, 12);
      expect(catalog.where((b) => b.matches('柯南道尔')), hasLength(2));
      expect(
        catalog.singleWhere((b) => b.translator != null).matches('Towle'),
        isTrue,
      );
      final sameTitle = Book(
        id: 'local',
        title: alice.title,
        author: alice.author,
        sourceType: 'epub',
        filePath: 'elsewhere.epub',
        addedAt: DateTime(2025),
        progressPercent: 0,
      );
      expect(isCuratedCatalogBook(sameTitle), isFalse);
      expect(alice.existing([sameTitle]), isNull);
      expect(
        alice.existing([
          sameTitle.copyWith(contentHash: Value(alice.alternateHashes.single)),
        ])?.id,
        'local',
      );
    },
  );

  test(
    'B1 malformed manifests cannot open foreign paths or bypass integrity and HTTPS',
    () async {
      final list =
          jsonDecode(await rootBundle.loadString('assets/books/booklist.json'))
              as List;
      for (final mutation in [
        {'bundledAsset': 'assets/books/../private.epub'},
        {'sha256': 'a'},
        {'byteLength': maxCatalogBytes + 1},
        {'chapterCount': 0},
        {'downloadUrl': 'http://example.invalid/test.epub'},
      ]) {
        expect(
          () => BooklistItem.fromJson({
            ...list.first as Map<String, dynamic>,
            ...mutation,
          }),
          throwsFormatException,
        );
      }
      expect(
        () => catalog.first.asDownload(
          Uri.parse('http://example.invalid/test.epub'),
        ),
        throwsArgumentError,
      );
      final remote = BooklistRepository(
        importService: service,
        mirror: 'https://example.invalid/samples/',
      );
      addTearDown(remote.dispose);
      final split = await remote.loadCatalog();
      expect(split.where((b) => b.isBundled), hasLength(3));
      expect(
        split.last.downloadUrl,
        'https://example.invalid/samples/walden.epub',
      );
    },
  );

  test(
    'B1 corrupt, oversized and redirected downloads leave no book, retry verifies and reopens offline',
    () async {
      final selected = catalog.first;
      final data = File(selected.bundledAsset!).readAsBytesSync();
      final remote = selected.asDownload(
        Uri.parse('https://example.invalid/story.epub'),
      );
      var requests = 0;
      final repo = BooklistRepository(
        importService: service,
        httpClient: MockClient.streaming((request, body) async {
          expect(request.followRedirects, isFalse);
          requests++;
          switch (requests) {
            case 1:
              return http.StreamedResponse(
                Stream.value(List.filled(data.length, 0)),
                200,
              );
            case 2:
              return http.StreamedResponse(
                Stream.value(data),
                200,
                contentLength: 1,
              );
            case 3:
              return http.StreamedResponse(Stream.value([...data, 2]), 200);
            case 4:
              return http.StreamedResponse(
                const Stream.empty(),
                302,
                headers: {'location': 'https://example.invalid/other'},
              );
            case 5:
              return http.StreamedResponse(Stream.value(data.sublist(2)), 200);
            default:
              return http.StreamedResponse(
                Stream.fromIterable([data.sublist(0, 97), data.sublist(97)]),
                200,
              );
          }
        }),
      );
      addTearDown(repo.dispose);
      for (var n = 0; n < 5; n++) {
        await expectLater(
          repo.addCatalogBookToLibrary(remote),
          throwsA(isA<LingferError>()),
        );
        expect(await db.booksDao.getAllBooks(), isEmpty);
        expect(dir.listSync(), isEmpty);
      }
      final id = await repo.addCatalogBookToLibrary(remote);
      expect(await repo.addCatalogBookToLibrary(remote), id);
      expect(requests, 6);
      expect(dir.listSync(), hasLength(1));
    },
  );

  test(
    'B1 an unresponsive host or paused stream can be cancelled before the next byte arrives',
    () async {
      final remote = catalog.first.asDownload(
        Uri.parse('https://example.invalid/short.epub'),
      );
      for (final paused in [false, true]) {
        final start = Completer<void>();
        final channel = StreamController<List<int>>();
        final held = Completer<http.StreamedResponse>();
        final repo = BooklistRepository(
          importService: service,
          httpClient: MockClient.streaming((request, body) async {
            start.complete();
            if (!paused) return held.future;
            channel.add([80]);
            return http.StreamedResponse(channel.stream, 200);
          }),
        );
        final token = BooklistDownloadCancelToken();
        final result = repo.addCatalogBookCancelable(
          remote,
          cancelToken: token,
        );
        await start.future;
        await Future<void>.delayed(Duration.zero);
        token.cancel();
        expect(await result.timeout(const Duration(seconds: 1)), isNull);
        if (!paused) held.complete(http.StreamedResponse(channel.stream, 200));
        await Future<void>.delayed(Duration.zero);
        expect(channel.hasListener, isFalse);
        await channel.close();
        repo.dispose();
      }
      expect(await db.booksDao.getAllBooks(), isEmpty);
    },
  );

  test(
    'B1 timeouts release the response and leave the library unchanged',
    () async {
      final channel = StreamController<List<int>>();
      final repo = BooklistRepository(
        importService: service,
        timeout: const Duration(milliseconds: 35),
        httpClient: MockClient.streaming(
          (_, body) async => http.StreamedResponse(channel.stream, 200),
        ),
      );
      final remote = catalog.first.asDownload(
        Uri.parse('https://example.invalid/short.epub'),
      );
      await expectLater(
        repo.addCatalogBookToLibrary(remote),
        throwsA(
          isA<LingferError>().having(
            (e) => e.kind,
            'kind',
            LingferErrorKind.timeout,
          ),
        ),
      );
      expect(channel.hasListener, isFalse);
      await channel.close();
      repo.dispose();
      expect(await db.booksDao.getAllBooks(), isEmpty);
    },
  );

  test(
    'B1 imports the full edition in a single transaction and copies only one-to-one anchors',
    () async {
      final sample = previousEditions.entries.firstWhere(
        (e) => e.value.id == 'alice-in-wonderland',
      );
      final full = catalog.singleWhere((b) => b.id == sample.value.id);
      const passage = 'A unique sentence, with the same punctuation.';
      Future<String> insert(String id, List<String> rows, String digest) =>
          service.persistParsedDocument(
            bookId: id,
            sourceType: 'catalog',
            filePath: '$id.epub',
            contentHash: digest,
            parsed: ParsedDocument(
              title: id,
              author: 'Fictional',
              chapters: [ParsedChapter(title: 'Chapter', paragraphs: rows)],
            ),
          );
      await insert('partial', [
        passage,
        'Refrain',
        'Old',
        'Repeat',
        'Repeat',
      ], sample.key);
      final source = await db.readerDao.rangeForBook('partial', 0, 10);
      final now = DateTime(2026);
      await db.booksDao.updateReadingProgress(
        bookId: 'partial',
        paragraphId: source.first.id,
        progressPercent: 1,
        textOffset: 4,
        openedAt: now,
      );
      for (final row in source) {
        await db.readerDao.ensureHighlight(
          id: 'hl${row.index}',
          bookId: 'partial',
          paragraphId: row.id,
          now: now,
        );
        await db.readerDao.insertBookmark(
          ReadingBookmarksCompanion.insert(
            id: 'bm${row.index}',
            bookId: 'partial',
            paragraphId: Value(row.id),
            createdAt: now,
          ),
        );
      }
      final old = await db.booksDao.getAllBooks();
      expect(full.existing(old), isNull);
      expect(full.hasPreviousSample(old), isTrue);
      await insert('full', [
        'Refrain',
        passage,
        'New',
        'Refrain',
        'Repeat',
      ], full.digest);
      final copied = (await db.booksDao.getBookById('full'))!;
      final target = (await db.readerDao.rangeForBook('full', 0, 10))[1];
      expect(copied.progressParagraphId, target.id);
      expect(copied.progressPercent, 0.25);
      expect(copied.progressOffset, 4);
      expect(
        (await db.readerDao.getBookmarks('full')).single.paragraphId,
        target.id,
      );
      expect(await db.readerDao.getHighlightedParagraphIds('full'), {
        target.id,
      });
      expect(await db.readerDao.getBookmarks('partial'), hasLength(5));
      expect(
        await db.readerDao.getHighlightedParagraphIds('partial'),
        hasLength(5),
      );
      expect(await db.booksDao.getAllBooks(), hasLength(2));
    },
  );

  testWidgets(
    'B1 search, filter, preview and back keep reader choices without inserting a book',
    (tester) async {
      final lexicon = SqliteLexiconRepository.openFile(
        dbPath: 'assets/lexicon/lexicon.db',
      );
      addTearDown(lexicon.close);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            booklistCatalogProvider.overrideWith((_) async => catalog),
            lexiconDataSourceProvider.overrideWith((_) async => lexicon),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: BooklistCatalogView(
                onBookOpened: (_) => fail('Unexpected import'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('分章慢读'));
      await tester.pumpAndSettle();
      expect(find.text('麦琪的礼物'), findsNothing);
      await tester.enterText(
        find.byKey(const ValueKey('catalog_search')),
        '卡罗尔',
      );
      await tester.pumpAndSettle();
      expect(find.text('爱丽丝梦游仙境'), findsOneWidget);
      await tester.tap(find.text('爱丽丝梦游仙境'));
      await tester.pumpAndSettle();
      expect(find.byType(GlossedParagraphText), findsOneWidget);
      expect(find.text('加入书架并阅读'), findsOneWidget);
      await tester.tap(find.textContaining('返回书目'));
      await tester.pumpAndSettle();
      expect(find.text('卡罗尔'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('catalog_filters')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('科幻'));
      final apply = find.text('应用筛选');
      await tester.ensureVisible(apply);
      await tester.tap(apply);
      await tester.pumpAndSettle();
      expect(find.text('没有找到匹配的书'), findsOneWidget);
      await tester.tap(find.text('清空搜索和筛选'));
      await tester.pumpAndSettle();
      expect(find.text('麦琪的礼物'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(await tester.runAsync(db.booksDao.getAllBooks), isEmpty);
    },
  );
}
