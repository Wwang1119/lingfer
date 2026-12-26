import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/features/importer/data/import_service.dart';
import 'package:lingfer/features/importer/data/v1_migration_service.dart';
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

  Future<void> record({String? path, String title = 'History'}) async {
    if (path != null) {
      await prefs.setString('lens_shelf_v2', jsonEncode([info(title, path)]));
    }
    await prefs.setInt('progress_topChunk_${title}_四级考点', 1);
    await prefs.setInt('bookmark_chunk_${title}_四级考点', 1);
  }

  Future<File> book(Directory dir, String name, String text) => File(
    p.join(dir.path, '$name.txt'),
  ).writeAsString('$text ${'batch ' * 200}done.');

  test(
    'one remaining namesake cannot replace a missing folder or subdirectory',
    () async {
      final file = await book(legacy, 'History', 'Different book');
      for (final old in [
        '/OLD/Documents/History.txt',
        '/OLD/Lingfer/ImportedBooks/sub/History.txt',
      ]) {
        expect(resolveV1RelocatedFile(old, [legacy]), isNull);
      }
      final nested = await Directory(p.join(legacy.path, 'sub')).create();
      final original = await book(nested, 'History', 'Original');
      expect(
        resolveV1RelocatedFile('/OLD/Lingfer/ImportedBooks/sub/History.txt', [
          legacy,
        ])?.path,
        original.path,
      );
      expect(await file.exists(), isTrue);
    },
  );

  test(
    'an orphan with the same title never claims a missing shelf entry, even on retry',
    () async {
      await record(path: '/OLD/Documents/elsewhere.txt');
      await prefs.setInt('bookmark_chunk_History_六级考点', 0);
      await book(legacy, '1122abcd_History', 'Unrelated text');
      final first = await migrate();
      expect(first.retryableFailures, hasLength(1));
      expect(await db.select(db.readingBookmarks).get(), isEmpty);
      final unrelated = (await db.booksDao.getAllBooks()).single;
      expect(unrelated.progressOffset ?? 0, 0);
      final docs = await Directory(p.join(parent.path, 'Documents')).create();
      await book(docs, 'elsewhere', 'Original');
      expect((await migrate(dirs: [legacy, docs])).retryableFailures, isEmpty);
      final restored = (await db.select(db.readingBookmarks).get()).single;
      expect(restored.bookId, isNot(unrelated.id));
      expect(restored.textOffset, 1000);
    },
  );

  test(
    'a title without a shelf owner is usable only for a unique orphan',
    () async {
      await book(legacy, '11111111_History', 'First');
      await book(legacy, '22222222_History', 'Second');
      await book(legacy, '33333333_Other', 'Third');
      await record();
      await record(title: 'Other');
      expect((await migrate()).newlyMigratedBooks, 3);
      final mark = (await db.select(db.readingBookmarks).get()).single;
      expect((await db.booksDao.getBookById(mark.bookId))!.title, 'Other');
    },
  );

  test(
    'scan titles participate in the same ambiguity check as unlinked books',
    () async {
      await record();
      await book(legacy, 'History', 'New book');
      await File(p.join(legacy.path, 'old.lingfer_scan.json')).writeAsString(
        jsonEncode({
          'title': 'History',
          'pages': [
            {
              'cache': {'rawText': 'Old scan ${'word ' * 240}'},
            },
          ],
        }),
      );
      expect((await migrate()).newlyMigratedBooks, 2);
      expect(await db.select(db.readingBookmarks).get(), isEmpty);
    },
  );

  test(
    'an asset cannot consume a shared title claimed by a different edition',
    () async {
      final source = await book(legacy, 'Other', 'First edition');
      await prefs.setString(
        'lens_shelf_v2',
        jsonEncode([
          info('History', source.path),
          info(
            'History',
            'assets/books/alice_in_wonderland.txt',
            source: 'asset',
          ),
        ]),
      );
      await record();
      expect((await migrate()).newlyMigratedBooks, 2);
      expect(await db.select(db.readingBookmarks).get(), isEmpty);
    },
  );

  test(
    'matching basenames outside known app folders do not prove relocation',
    () async {
      final file = await book(legacy, 'Other', 'Unrelated');
      final id = await importer.importFromFile(file);
      await record(path: '/old/History.txt');
      await prefs.setString(
        kV1MigrationLedgerPrefsKey,
        jsonEncode({
          'succeededBooks': {'/new/History.txt': id},
        }),
      );
      done = true;
      await migrate();
      expect(await db.readerDao.getBookmarks(id), isEmpty);
    },
  );

  for (final same in [false, true]) {
    test(
      'completed migrations honour the relative path after iOS container relocation (same $same)',
      () async {
        final source = await book(legacy, 'History', 'Restored');
        final id = await importer.importFromFile(source);
        final root = same ? 'Lingfer/ImportedBooks' : 'Documents';
        await record(path: '/OLD/$root/History.txt');
        await prefs.setString(
          kV1MigrationLedgerPrefsKey,
          jsonEncode({
            'succeededBooks': {source.path: id},
          }),
        );
        done = true;
        expect((await migrate()).newlyMigratedBooks, 0);
        expect(await db.readerDao.getBookmarks(id), hasLength(same ? 1 : 0));
      },
    );
  }
}
