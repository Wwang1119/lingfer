import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/vocab_dao.dart';
import 'package:lingfer/core/storage/book_storage_paths.dart';
import 'package:lingfer/features/importer/data/import_service.dart';
import 'package:lingfer/features/importer/data/v1_migration_service.dart';
import 'package:lingfer/features/importer/data/v1_text_anchors.dart';
import 'package:lingfer/features/importer/data/v1_vocab_migrator.dart';
import 'package:lingfer/features/importer/domain/parsed_document.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory parent, legacy, storage;
  late AppDatabase db;
  late ImportService importer;
  late SharedPreferences prefs;
  bool done = false;
  setUp(() async {
    done = false;
    parent = await Directory.systemTemp.createTemp('legacy_lingfer_');
    legacy = await Directory(
      p.join(parent.path, 'Lingfer', 'ImportedBooks'),
    ).create(recursive: true);
    storage = await Directory(p.join(parent.path, 'v2')).create();
    db = AppDatabase.inMemory();
    importer = ImportService(
      booksDao: db.booksDao,
      storageDirProvider: () async => storage,
    );
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });
  tearDown(() async {
    await db.close();
    await parent.delete(recursive: true);
  });
  Future<V1MigrationReport> migrate({List<Directory>? dirs}) =>
      V1MigrationService(
        importService: importer,
        booksDao: db.booksDao,
        readerDao: db.readerDao,
        vocabDao: db.vocabDao,
        prefs: prefs,
        legacyDirsProvider: () async => dirs ?? [legacy],
      ).runMigration(
        alreadyMigrated: done,
        markMigrated: () async {
          done = true;
        },
      );

  Map<String, String> info(
    String title,
    String path, {
    String source = 'localFile',
    String level = 'cet4',
  }) => {
    'title': title,
    'author': 'Sample',
    'level': level,
    'defaultLevel': level,
    'source': source,
    'locator': path,
  };

  test(
    'a04b2e7 shelf uses exam labels and 1000-unit chunks, never paragraph indices',
    () async {
      final body =
          '${'A' * 720}\n\n${'B' * 1000}TARGET is in the second paragraph.\n\nLast paragraph.';
      final file = await File(
        p.join(legacy.path, '0123abcd_legacy.txt'),
      ).writeAsString(body);
      await prefs.setString(
        'lens_shelf_v2',
        jsonEncode([info('Legacy', file.path)]),
      );
      await prefs.setInt('progress_topChunk_Legacy_四级考点', 2);
      await prefs.setString(
        'bookmarks_chunk_Legacy_四级考点',
        '[{"i":0},{"i":1},{"i":2,"t":1700000000123}]',
      );
      await prefs.setInt('progress_page_Legacy_四级考点_p_1234567', 17);
      await prefs.setString(
        'highlights_chunk_Legacy_四级考点',
        '[{"i":2,"x":"TARGET is in the second paragraph."}]',
      );
      final report = await migrate();
      expect(report.retryableFailures, isEmpty);
      expect(report.migratedHighlightsCount, 1);
      final book = (await db.booksDao.getAllBooks()).single;
      final paragraph = (await db.readerDao.getParagraphById(
        book.progressParagraphId!,
      ))!;
      expect(paragraph.index, 1);
      expect(book.progressOffset, 1000);
      expect(
        paragraph.content.substring(book.progressOffset!),
        startsWith('TARGET'),
      );
      final marks = await db.readerDao.getBookmarks(book.id);
      expect(marks, hasLength(4));
      expect(
        marks.firstWhere((m) => m.legacyIndex == 0).paragraphId,
        isNotNull,
      );
      expect(
        marks.firstWhere((m) => m.legacyIndex == 2).excerpt,
        startsWith('TARGET'),
      );
      expect(marks.firstWhere((m) => m.legacyIndex == 17).paragraphId, isNull);
      expect(
        marks.firstWhere((m) => m.legacyIndex == 17).legacyUnit,
        'resumePage',
      );
      expect((await migrate()).newlyMigratedBooks, 0);
      expect(await file.readAsString(), body);
    },
  );

  test(
    'full 2.1.x TXT assets match the source manifest and preserve three different positions',
    () async {
      final catalog =
          jsonDecode(
                await rootBundle.loadString(
                  'assets/licenses/public-domain-books.json',
                ),
              )
              as Map;
      final items = (catalog['books'] as List).cast<Map>();
      final levelLabels = {
        'gaokao': '高考词汇',
        'zhongkao': '中考词汇',
        'kaoyan': '考研英语',
      };
      final shelf = <Map<String, String>>[];
      final wanted = <String, String>{};
      for (var i = 0; i < items.length; i++) {
        final item = items[i];
        final bytes = await rootBundle.load(item['asset']);
        final raw = bytes.buffer.asUint8List(
          bytes.offsetInBytes,
          bytes.lengthInBytes,
        );
        expect(sha256.convert(raw).toString(), item['assetSha256']);
        final level = levelLabels.keys.elementAt(i);
        final title = item['title'] as String;
        shelf.add(info(title, item['asset'], source: 'asset', level: level));
        final chunk = 38 + i;
        final source = utf8.decode(raw);
        final offset = LegacyTextAnchors.starts(source).elementAt(chunk);
        final probe = source
            .substring(offset)
            .trimLeft()
            .replaceAll(RegExp(r'\s+'), ' ')
            .substring(0, 24);
        wanted[title] = probe;
        final key = '${title}_${levelLabels[level]}';
        await prefs.setInt('progress_topChunk_$key', chunk);
        await prefs.setInt('bookmark_chunk_$key', chunk);
      }
      await prefs.setString('lens_shelf_v2', jsonEncode(shelf));
      final report = await migrate();
      expect(
        report.isComplete,
        isTrue,
        reason: report.retryableFailures.map((e) => e.reason).join(','),
      );
      expect(report.newlyMigratedBooks, items.length);
      for (final book in await db.booksDao.getAllBooks()) {
        final f = BookStoragePaths.resolveFile(book.filePath)!;
        expect(f.path, endsWith('.txt'));
        expect(
          sha256.convert(await f.readAsBytes()).toString(),
          book.contentHash,
        );
        final mark = (await db.readerDao.getBookmarks(book.id)).single;
        expect(mark.paragraphId, book.progressParagraphId);
        expect(mark.textOffset, book.progressOffset);
        expect(
          mark.excerpt.replaceAll(RegExp(r'\s+'), ' '),
          startsWith(wanted[book.title]!),
        );
        expect(book.progressPercent, greaterThan(0));
      }
      expect((await migrate()).newlyMigratedBooks, 0);
    },
  );

  test(
    'already upgraded shelves recover real level labels without overwriting new reading progress',
    () async {
      final source = await File(
        p.join(legacy.path, 'legacy.txt'),
      ).writeAsString('${'alpha ' * 340}An unusual final thought.');
      final id = await importer.importFromFile(source);
      final entry = (await db.booksDao.getBookById(id))!;
      await db.booksDao.updateReadingProgress(
        bookId: id,
        paragraphId: entry.progressParagraphId!,
        progressPercent: .5,
        openedAt: DateTime(2026),
        textOffset: 72,
      );
      await prefs.setString(
        'lens_shelf_v2',
        jsonEncode([info('Legacy', source.path, level: 'cet6')]),
      );
      await prefs.setString(
        kV1MigrationLedgerPrefsKey,
        jsonEncode({
          'succeededBooks': {source.path: id},
        }),
      );
      await prefs.setInt('progress_topChunk_Legacy_六级考点', 1);
      await prefs.setInt('bookmark_chunk_Legacy_六级考点', 2);
      await prefs.setString(
        'highlights_chunk_Legacy_六级考点',
        '[{"x":"An unusual final thought."}]',
      );
      done = true;
      expect((await migrate()).newlyMigratedBooks, 0);
      expect((await db.booksDao.getBookById(id))?.progressOffset, 72);
      final mark = (await db.readerDao.getBookmarks(id)).single;
      expect(mark.textOffset, 2000);
      expect(
        await db.readerDao.getHighlightedParagraphIds(id),
        contains(entry.progressParagraphId),
      );
      await db.readerDao.removeBookmark(id, mark.id);
      await migrate();
      expect(await db.readerDao.getBookmarks(id), isEmpty);
    },
  );
  test(
    'retired assets never attach to a different edition with the same name',
    () async {
      await prefs.setString(
        'lens_shelf_v2',
        jsonEncode([
          info('茶馆', 'assets/books/cha_guan.epub', source: 'asset'),
          info('我这一辈子', 'assets/books/wo_zhe_yi_bei_zi.epub', source: 'asset'),
          info('Sample', 'assets/books/sample_paper.pdf', source: 'asset'),
        ]),
      );
      await prefs.setInt('bookmark_chunk_茶馆_四级考点', 2);
      await importer.importTextBytes(
        bytes: utf8.encode('Synthetic different book.'),
        title: '茶馆',
        author: 'Other',
      );
      final report = await migrate();
      expect(report.retryableFailures, hasLength(3));
      expect(
        report.retryableFailures.every((e) => e.reason.contains('相同版本')),
        isTrue,
      );
      expect(done, isFalse);
      expect(prefs.getInt('bookmark_chunk_茶馆_四级考点'), 2);
      expect(await db.select(db.readingBookmarks).get(), isEmpty);
    },
  );

  test(
    'same filename across folders resolves to the matching iOS location only',
    () async {
      final docs = await Directory(p.join(parent.path, 'Documents')).create();
      final a = await File(p.join(docs.path, 'same.txt')).writeAsString('A.');
      final b = await File(p.join(legacy.path, 'same.txt')).writeAsString('B.');
      expect(
        resolveV1RelocatedFile('/OLD/Lingfer/ImportedBooks/same.txt', [
          docs,
          legacy,
        ])?.path,
        b.path,
      );
      expect(
        resolveV1RelocatedFile('/OLD/Documents/same.txt', [legacy, docs])?.path,
        a.path,
      );
      expect(
        resolveV1RelocatedFile('/OLD/Lingfer/ScanBooks/same.txt', [
          docs,
          legacy,
        ]),
        isNull,
      );
      expect(
        resolveV1RelocatedFile('/OLD/Documents/../same.txt', [docs]),
        isNull,
      );
      await prefs.setString(
        'lens_shelf_v2',
        jsonEncode([info('Same', a.path), info('Same', b.path)]),
      );
      await prefs.setInt('bookmark_page_Same_四级考点', 2);
      expect((await migrate(dirs: [docs, legacy])).newlyMigratedBooks, 2);
      expect(await db.select(db.readingBookmarks).get(), isEmpty);
    },
  );

  test(
    'corrupt shelf entry does not hide valid entries or seal recovery early',
    () async {
      final file = await File(
        p.join(legacy.path, 'sample.txt'),
      ).writeAsString('Keep me.');
      await prefs.setString(
        'lens_shelf_v2',
        jsonEncode([
          {'title': 1},
          info('Good', file.path),
        ]),
      );
      final result = await migrate();
      expect(result.newlyMigratedBooks, 1);
      expect(result.isComplete, isFalse);
      expect(result.retryableFailures.single.key, 'legacy-shelf');
      expect(done, isFalse);
      await prefs.setString(
        'lens_shelf_v2',
        jsonEncode([info('Good', file.path)]),
      );
      expect((await migrate()).isComplete, isTrue);
      expect(await db.booksDao.getAllBooks(), hasLength(1));
    },
  );

  test(
    'legacy vocabulary preserves extra contexts and only links unique sentences beyond 8000 paragraphs',
    () async {
      const common = 'It was a long journey.';
      const unique = 'They waited on the river bank.';
      for (final id in ['first', 'second']) {
        await importer.persistParsedDocument(
          bookId: id,
          sourceType: 'txt',
          filePath: '$id.txt',
          parsed: ParsedDocument(
            title: id,
            author: 'test',
            chapters: [
              ParsedChapter(
                title: 'A',
                paragraphs: [
                  common,
                  if (id == 'second') ...[
                    for (int i = 0; i < 8001; i++) 'Row $i',
                    unique,
                  ],
                ],
              ),
            ],
          ),
        );
      }
      await prefs.setString(
        'companion_saved_v1',
        jsonEncode([
          {'word': 'journey', 'context': common, 'translation': '旅途'},
          {'word': 'bank', 'context': unique, 'translation': '岸'},
          {
            'word': 'bank',
            'context': 'She visited the bank.',
            'translation': '银行',
          },
        ]),
      );
      final helper = V1LegacyStateMigrator(
        booksDao: db.booksDao,
        readerDao: db.readerDao,
        vocabDao: db.vocabDao,
      );
      expect((await helper.migrateKnownAndSavedVocab(prefs)).vocabCount, 2);
      expect((await helper.migrateKnownAndSavedVocab(prefs)).vocabCount, 0);
      final journey = await db.vocabDao.getVocabByLemma('journey');
      expect(journey?.bookId, isEmpty);
      final bank = await db.vocabDao.getVocabByLemma('bank');
      expect(bank?.bookId, 'second');
      expect(
        (await db.readerDao.getParagraphById(bank!.paragraphId))?.index,
        8002,
      );
      expect(await db.vocabDao.getContextsForVocab(bank.id), hasLength(2));
    },
  );
}
