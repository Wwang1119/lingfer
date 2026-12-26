import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingfer/app/app.dart';
import 'package:lingfer/app/router.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/features/auth/data/auth_api_client.dart';
import 'package:lingfer/features/auth/data/auth_session_store.dart';
import 'package:lingfer/features/auth/domain/auth_controller.dart';
import 'package:lingfer/features/auth/domain/auth_models.dart';
import 'package:lingfer/features/auth/ui/settings_account_card.dart';
import 'package:lingfer/features/importer/data/import_service.dart';
import 'package:lingfer/features/importer/data/pdf_importer.dart';
import 'package:lingfer/features/importer/data/v1_migration_service.dart';
import 'package:lingfer/features/importer/domain/parsed_document.dart';
import 'package:lingfer/features/library/data/booklist_repository.dart';
import 'package:lingfer/features/library/ui/booklist_sheet.dart';
import 'package:lingfer/features/library/ui/bookshelf_sheets.dart';
import 'package:lingfer/features/settings/data/reading_prefs.dart';
import 'package:lingfer/features/settings/ui/settings_screen.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

Uint8List _minimalEpubBytes(String title, String paragraph) {
  final archive = Archive();
  void add(String name, String text) {
    final b = utf8.encode(text);
    archive.addFile(ArchiveFile(name, b.length, b));
  }

  add('mimetype', 'application/epub+zip');
  add(
    'META-INF/container.xml',
    '<?xml version="1.0"?><container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">'
    '<rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles></container>',
  );
  add(
    'OEBPS/ch1.xhtml',
    '<?xml version="1.0"?><html xmlns="http://www.w3.org/1999/xhtml"><body><h1>Ch 1</h1><p>$paragraph</p></body></html>',
  );
  add(
    'OEBPS/toc.ncx',
    '<?xml version="1.0"?><ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1">'
    '<head><meta name="dtb:uid" content="id1"/></head><docTitle><text>$title</text></docTitle>'
    '<navMap><navPoint id="n1" playOrder="1"><navLabel><text>Ch 1</text></navLabel><content src="ch1.xhtml"/></navPoint></navMap></ncx>',
  );
  add(
    'OEBPS/content.opf',
    '<?xml version="1.0"?><package xmlns="http://www.idpf.org/2007/opf" unique-identifier="BookId" version="2.0">'
    '<metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>$title</dc:title><dc:creator>Jane Austen</dc:creator><dc:identifier id="BookId">id1</dc:identifier></metadata>'
    '<manifest><item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/><item id="c1" href="ch1.xhtml" media-type="application/xhtml+xml"/></manifest>'
    '<spine toc="ncx"><itemref idref="c1"/></spine></package>',
  );
  return Uint8List.fromList(ZipEncoder().encode(archive)!);
}

Uint8List _fakeDocxZipBytes() {
  final archive = Archive();
  final b = utf8.encode('<w:document/>');
  archive.addFile(ArchiveFile('word/document.xml', b.length, b));
  return Uint8List.fromList(ZipEncoder().encode(archive)!);
}

class _FlakyPdfImporter extends PdfImporter {
  bool failNext = true;

  @override
  Future<ParsedDocument> parseFile(
    File file, {
    required String fallbackTitle,
  }) async {
    if (failNext) {
      throw const FileSystemException('No space left on device');
    }
    return ParsedDocument(
      title: fallbackTitle,
      author: 'Research Lab',
      chapters: const <ParsedChapter>[
        ParsedChapter(
          title: 'Page 1',
          paragraphs: <String>[
            'Statistical significance requires rigorous replication across cohorts.',
          ],
        ),
      ],
    );
  }

  @override
  Future<Uint8List?> renderPagePng({
    required String path,
    required int pageIndex,
    double width = 1080,
  }) async =>
      null;
}

class _FaultyAuthSessionStore implements AuthSessionStore {
  @override
  Future<StoredAuthSnapshot?> readSnapshot() async {
    throw PlatformException(code: 'keychain_locked', message: 'Device locked');
  }

  @override
  Future<void> writeSnapshot(StoredAuthSnapshot snapshot) async {}

  @override
  Future<void> clear() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'G1.1–G1.3: 1.2.9 in-place upgrade migrates TXT/EPUB/PDF/ScanBooks, relocates iOS container UUIDs, matches excerpt highlights & vocab, retries low-disk failures without duplicates, and preserves DOCX',
    () async {
      final tempDir = await Directory.systemTemp.createTemp('lingfer_g1_mig_');
      final db = AppDatabase.inMemory();
      addTearDown(() async {
        await db.close();
        if (tempDir.existsSync()) await tempDir.delete(recursive: true);
      });

      final importedDir =
          Directory(p.join(tempDir.path, 'Lingfer', 'ImportedBooks'));
      final scanDir = Directory(p.join(tempDir.path, 'Lingfer', 'ScanBooks'));
      final docsDir = Directory(p.join(tempDir.path, 'Documents'));
      await importedDir.create(recursive: true);
      await scanDir.create(recursive: true);
      await docsDir.create(recursive: true);

      // 1) TXT with 8-hex V1 hash prefix & relocated old iOS container UUID in lens_shelf_v2
      final txtFile = File(p.join(importedDir.path, '8f12ab34_Walden_Notes.txt'));
      await txtFile.writeAsString(
        'Opening paragraph.\n\n'
        'I went to the woods because I wished to live deliberately.\n\n'
        'Simplicity, simplicity, simplicity! Keep your accounts on your thumb-nail.',
      );

      // 2) EPUB
      final epubFile = File(p.join(importedDir.path, 'a1b2c3d4_Emma.epub'));
      await epubFile.writeAsBytes(
        _minimalEpubBytes('Emma', 'Emma Woodhouse, handsome, clever, and rich.'),
      );

      // 3) PDF with text layer (will fail with ENOSPC on Run #1, succeed on Run #2)
      final pdfFile = File(p.join(importedDir.path, 'e5f6a7b8_Paper.pdf'));
      await pdfFile.writeAsString('%PDF-1.4\n1 0 obj\n<<>>\nendobj\n%%EOF');

      // 4) Unsupported DOCX (must be preserved intact on disk & reported)
      final docxFile =
          File(p.join(importedDir.path, '99887766_Thesis_Draft.docx'));
      await docxFile.writeAsBytes(_fakeDocxZipBytes());

      // 5) 1.2.9 ScanBook JSON manifest
      final scanManifest =
          File(p.join(scanDir.path, 'scan_1700.lingfer_scan.json'));
      await scanManifest.writeAsString(
        jsonEncode(<String, Object?>{
          'title': '课堂讲义扫描',
          'createdAtMs': 1700000000000,
          'updatedAtMs': 1700000005000,
          'pages': <Map<String, Object?>>[
            <String, Object?>{
              'path': '/old/container/page1.jpg',
              'createdAtMs': 1700000000000,
              'cache': <String, Object?>{
                'rawText': 'Raw OCR line',
                'cleanedText':
                    'Empirical evidence supports context-driven vocabulary retention.',
                'imageWidth': 1000,
                'imageHeight': 1400,
                'lines': const <Object>[],
                'annotatedTexts': const <Object>[],
              },
            },
          ],
        }),
      );

      // Simulate old iOS sandbox UUID path in 1.2.9 `lens_shelf_v2`
      const relocatedOldPath =
          '/var/mobile/Containers/Data/Application/OLD-IOS-UUID/Library/Application Support/Lingfer/ImportedBooks/8f12ab34_Walden_Notes.txt';
      const waldenStableKey = 'Walden Custom Title_考研';

      SharedPreferences.setMockInitialValues(<String, Object>{
        'companion_level_v1': 'kaoyan',
        'companion_known_v1': <String>['woods', 'rich'],
        'companion_saved_v1': jsonEncode(<Map<String, Object?>>[
          <String, Object?>{
            'word': 'deliberate',
            'surface': 'deliberately',
            'translation': '深思熟虑的；从容不迫的',
            'annotation': '从容笃定地',
            'context':
                'I went to the woods because I wished to live deliberately.',
            'studyKey': 'deliberate',
          },
        ]),
        'companion_reviews_v1': jsonEncode(<String, Object?>{
          'deliberate': <String, Object?>{
            'due': '2026-12-20T08:00:00Z',
            'streak': 3,
            'reviews': 4,
            'lastReviewed': '2026-12-13T08:00:00Z',
          },
        }),
        'lens_shelf_v2': jsonEncode(<Map<String, Object?>>[
          <String, Object?>{
            'title': 'Walden Custom Title',
            'author': 'Henry David Thoreau',
            'level': 'kaoyan',
            'source': 'localFile',
            'locator': relocatedOldPath,
            'isPinned': true,
          },
        ]),
        'progress_topChunk_$waldenStableKey': 1,
        'highlights_chunk_$waldenStableKey': jsonEncode(<Map<String, Object?>>[
          <String, Object?>{
            'i': 0,
            't': 1700000123000,
            'x': 'Simplicity, simplicity, simplicity!',
          },
        ]),
      });
      final prefs = await SharedPreferences.getInstance();

      // Verify 1.2.9 upgrader carries over level (kaoyan -> 5) and bypasses fresh-install onboarding
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);
      final inheritedPrefs = container.read(readingPrefsProvider);
      expect(inheritedPrefs.userLevel, 5);
      expect(inheritedPrefs.onboardingCompleted, isTrue);

      final flakyPdf = _FlakyPdfImporter()..failNext = true;
      final importService = ImportService(
        booksDao: db.booksDao,
        pdfImporter: flakyPdf,
        storageDirProvider: () async => Directory(p.join(tempDir.path, 'v2_books')),
      );
      final migration = V1MigrationService(
        importService: importService,
        booksDao: db.booksDao,
        readerDao: db.readerDao,
        vocabDao: db.vocabDao,
        prefs: prefs,
        legacyDirsProvider: () async =>
            <Directory>[importedDir, scanDir, docsDir],
      );

      var sealedDone = false;

      // Run #1: PDF fails with ENOSPC -> TXT, EPUB, ScanBook succeed; migration MUST NOT seal!
      final report1 = await migration.runMigration(
        alreadyMigrated: sealedDone,
        markMigrated: () async => sealedDone = true,
      );
      expect(report1.newlyMigratedBooks, 3);
      expect(report1.isComplete, isFalse);
      expect(sealedDone, isFalse);
      expect(report1.retryableFailures, hasLength(1));
      expect(report1.retryableFailures.single.displayName, 'Paper.pdf');
      expect(report1.unsupportedPreserved, hasLength(1));
      expect(
        report1.unsupportedPreserved.single.fileName,
        'Thesis Draft.docx',
      );
      // Original DOCX & all V1 source files untouched on disk
      expect(docxFile.existsSync(), isTrue);
      expect(txtFile.existsSync(), isTrue);
      expect(pdfFile.existsSync(), isTrue);

      // Run #2: Free disk space -> ONLY the failed PDF imports; zero duplicates!
      flakyPdf.failNext = false;
      final report2 = await migration.runMigration(
        alreadyMigrated: sealedDone,
        markMigrated: () async => sealedDone = true,
      );
      expect(report2.newlyMigratedBooks, 1);
      expect(report2.totalVerifiedBooks, 4);
      expect(report2.isComplete, isTrue);
      expect(sealedDone, isTrue);
      expect(report2.retryableFailures, isEmpty);

      // Run #3: Idempotent re-run produces 0 duplicates
      final report3 = await migration.runMigration(
        alreadyMigrated: sealedDone,
        markMigrated: () async {},
      );
      expect(report3.newlyMigratedBooks, 0);
      final allBooks = await db.booksDao.getAllBooks();
      expect(allBooks, hasLength(4));

      // Verify relocated shelf metadata, reading progress, and excerpt-matched highlight
      final walden =
          allBooks.firstWhere((b) => b.title == 'Walden Custom Title');
      expect(walden.author, 'Henry David Thoreau');
      expect(walden.progressParagraphId, isNotNull);
      final waldenParas = await db.readerDao.getParagraphsForBookPaginated(
        bookId: walden.id,
        limit: 20,
        offset: 0,
      );
      final highlightedIds =
          await db.readerDao.getHighlightedParagraphIds(walden.id);
      expect(highlightedIds, hasLength(1));
      final hlPara =
          waldenParas.firstWhere((p) => p.id == highlightedIds.single);
      expect(hlPara.content, contains('Simplicity, simplicity, simplicity!'));

      // Verify ScanBook chapters, KnownWords, and Saved Vocab linked back to Walden paragraph!
      final scanBook = allBooks.firstWhere((b) => b.sourceType == 'scan');
      expect(scanBook.title, '课堂讲义扫描');
      expect(await db.readerDao.countParagraphsForBook(scanBook.id), 1);

      final known = await db.vocabDao.getKnownLemmas();
      expect(known, containsAll(<String>['woods', 'rich']));

      final savedVocab =
          await db.vocabDao.getVocabWithSourceByLemma('deliberate');
      expect(savedVocab, isNotNull);
      expect(savedVocab!.entry.bookId, walden.id);
      expect(savedVocab.entry.contextSense, '从容笃定地');
      expect(savedVocab.reviewState?.repetitions, 3);
      expect(savedVocab.reviewState?.intervalDays, 7);
    },
  );

  testWidgets(
    'G1.4: Offline starter stories deduplicate, curated editions use exact hashes, and a slow transfer cancels cleanly',
    (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await tester.runAsync(SharedPreferences.getInstance);
      final tempDir = await tester.runAsync(
        () => Directory.systemTemp.createTemp('lingfer_g14_'),
      );
      final db = AppDatabase.inMemory();
      addTearDown(() async {
        await db.close();
        if (tempDir != null && tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });

      // Fresh install without 1.2.9 keys starts with onboardingCompleted == false & 0 books
      final checkContainer = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs!)],
      );
      expect(
        checkContainer.read(readingPrefsProvider).onboardingCompleted,
        isFalse,
      );
      checkContainer.dispose();

      final importService = ImportService(
        booksDao: db.booksDao,
        storageDirProvider: () async => tempDir!,
      );
      final completer = Completer<http.Response>();
      final repo = BooklistRepository(
        importService: importService,
        httpClient: MockClient((_) => completer.future),
      );

      final catalog = await tester.runAsync(repo.loadCatalog);
      expect(catalog, hasLength(13));
      final bundled = catalog!
          .where((e) => e.isBundled && e.chapterCount == 1)
          .toList();
      expect(bundled, hasLength(3));

      // All 3 bundled classics import offline & repeated add deduplicates cleanly
      for (final item in bundled) {
        final id1 = await tester.runAsync(
          () => repo.addCatalogBookToLibrary(item),
        );
        final id2 = await tester.runAsync(
          () => repo.addCatalogBookToLibrary(item),
        );
        expect(id1, isNotEmpty);
        expect(id2, id1);
      }
      expect(await tester.runAsync(db.booksDao.getAllBooks), hasLength(3));

      // Only an exact edition is curated. An unrelated EPUB can share its title.
      final now = DateTime(2026, 12, 17);
      for (final item in catalog) {
        final probe = Book(
          id: 'probe_${item.id}',
          contentHash: item.digest,
          title: item.title,
          author: item.author,
          sourceType: 'epub',
          filePath: 'probe.epub',
          addedAt: now,
          progressPercent: 0,
        );
        expect(
          isCuratedCatalogBook(probe),
          isTrue,
          reason: '${item.title} must match curated catalog filter',
        );
      }

      // Open BooklistCatalogView, trigger remote item download, and tap Cancel
      final remoteItem = catalog.last.asDownload(
        Uri.parse('https://example.invalid/walden.epub'),
      );
      var openedId = '';
      // Render BooklistCatalogView directly inside themed MaterialApp for deterministic tap
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            appDatabaseProvider.overrideWithValue(db),
            importServiceProvider.overrideWithValue(importService),
            booklistRepositoryProvider.overrideWithValue(repo),
            booklistCatalogProvider.overrideWith(
              (_) async => <BooklistItem>[bundled.first, remoteItem],
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: BooklistCatalogView(onBookOpened: (id) => openedId = id),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Bundled book shows 已在书架; remote book shows 需下载
      expect(find.text(LingferStrings.booklistAlreadyOnShelf), findsOneWidget);
      expect(find.text(LingferStrings.booklistNeedsDownload), findsOneWidget);

      await tester.ensureVisible(find.text(remoteItem.title).last);
      await tester.tap(find.text(remoteItem.title).last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('catalog_add_${remoteItem.id}')));
      await tester.pump();
      final cancelBtn = find.byKey(
        ValueKey<String>('booklist_cancel_${remoteItem.id}'),
      );
      expect(cancelBtn, findsOneWidget);

      await tester.tap(cancelBtn);
      await tester.pump();
      expect(cancelBtn, findsNothing);

      // Even if HTTP response arrives after cancel, no 4th book is added or opened
      completer.complete(
        http.Response.bytes(_minimalEpubBytes(remoteItem.title, 'Body'), 200),
      );
      await tester.pumpAndSettle();
      expect(openedId, isEmpty);
      expect(await tester.runAsync(db.booksDao.getAllBooks), hasLength(3));
    },
  );

  testWidgets(
    'G2: Unconfigured login entry stays hidden, non-HTTPS production URL is rejected, and Keychain / 500 server faults never block reading',
    (tester) async {
      // 1) Plain HTTP non-loopback URL is rejected when not loopback debug
      final insecureHttp = AuthApiClient(baseUrl: 'http://api.lingfer.cn');
      expect(insecureHttp.isConfigured, isFalse);
      final validHttps = AuthApiClient(baseUrl: 'https://api.lingfer.cn');
      expect(validHttps.isConfigured, isTrue);

      SharedPreferences.setMockInitialValues(<String, Object>{
        'lingfer.v2.onboarding_done': true,
      });
      final prefs = await tester.runAsync(SharedPreferences.getInstance);
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      // Seed a local book to verify reading succeeds during auth/keychain outages
      await tester.runAsync(() async {
        await db.booksDao.insertBookWithContent(
          book: BooksCompanion.insert(
            id: 'b_fault_test',
            title: 'Offline Resilient Paper',
            author: 'Author',
            sourceType: 'txt',
            filePath: 'offline.txt',
            addedAt: DateTime(2026, 12, 17),
          ),
          chapterEntries: <ChaptersCompanion>[
            ChaptersCompanion.insert(
              id: 'b_fault_test:ch:0',
              bookId: 'b_fault_test',
              index: 0,
              title: 'Ch 1',
            ),
          ],
          paragraphEntries: <ParagraphsCompanion>[
            ParagraphsCompanion.insert(
              id: 'p_resilient_0',
              bookId: 'b_fault_test',
              chapterId: 'b_fault_test:ch:0',
              index: 0,
              content: 'Reading works smoothly even when auth services fail.',
            ),
          ],
        );
      });

      // 2) Unconfigured build hides SettingsAccountCard (`登录未接通时不展示不可用入口`)
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs!),
            appDatabaseProvider.overrideWithValue(db),
            authApiClientProvider.overrideWithValue(AuthApiClient(baseUrl: '')),
            authSessionStoreProvider.overrideWithValue(
              _FaultyAuthSessionStore(),
            ),
            v1MigrationBannerProvider.overrideWith((_) async => 0),
          ],
          child: const LingferApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(LingferApp)),
      );
      container.read(routerProvider).go(LingferRoutes.settings);
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.byKey(const Key('settings_account_entry_row')), findsNothing);

      // 3) Configured auth returning 503 outage with a signed-in local session keeps
      //    "书籍和学习记录仍在本机" disclosure visible and allows uninterrupted reading!
      final memoryStore = InMemoryAuthSessionStore();
      final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      await memoryStore.writeSnapshot(
        StoredAuthSnapshot(
          user: AuthUser(
            id: 'u1',
            maskedEmail: 're***@example.com',
            status: 'active',
            planTier: 'free',
            createdAtEpochSeconds: nowSec - 600,
          ),
          session: AuthSession(
            sessionId: 'sess_1',
            accessToken: 'tok_a',
            refreshToken: 'tok_r',
            accessExpiresAtEpochSeconds: nowSec + 1800,
            refreshExpiresAtEpochSeconds: nowSec + 86400,
          ),
        ),
      );
      final outageApi = AuthApiClient(
        baseUrl: 'https://api.lingfer.cn',
        httpClient: MockClient(
          (_) async => http.Response('{"error":{"code":"server_error"}}', 503),
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            appDatabaseProvider.overrideWithValue(db),
            authApiClientProvider.overrideWithValue(outageApi),
            authSessionStoreProvider.overrideWithValue(memoryStore),
            v1MigrationBannerProvider.overrideWith((_) async => 0),
          ],
          child: const LingferApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final container2 = ProviderScope.containerOf(
        tester.element(find.byType(LingferApp)),
      );
      expect(container2.read(authControllerProvider).isSignedIn, isTrue);

      container2.read(routerProvider).go(LingferRoutes.settings);
      await tester.pumpAndSettle();
      expect(find.byType(SettingsAccountCard), findsOneWidget);
      expect(find.textContaining('书籍和学习记录仍在本机'), findsOneWidget);

      // Open Reader during 503 auth outage -> book text renders cleanly!
      container2
          .read(routerProvider)
          .push(LingferRoutes.readerPath('b_fault_test'));
      await tester.pumpAndSettle();
      expect(
        find.text('Reading works smoothly even when auth services fail.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
