import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/vocab_dao.dart';
import 'package:lingfer/features/importer/data/import_service.dart';
import 'package:lingfer/features/importer/data/v1_migration_service.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

class _RejectedLedger extends Fake implements SharedPreferences {
  bool reloadCalled = false;
  String? cache;
  @override
  Object? get(String key) => key == kV1MigrationLedgerPrefsKey ? cache : null;
  @override
  Future<bool> setString(String key, String value) async {
    cache = value;
    return false;
  }

  @override
  Future<void> reload() async {
    cache = null;
    reloadCalled = true;
  }
}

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
    'legacy locators keep exact fallback files but never import a symlink target as a book',
    () async {
      final external = await File(
        p.join(parent.path, 'outside.txt'),
      ).writeAsString('Outside.');
      expect(
        resolveV1RelocatedFile(external.path, [legacy])?.path,
        external.path,
      );
      final link = await Link(
        p.join(legacy.path, 'other.txt'),
      ).create(external.path);
      await prefs.setString(
        'lens_shelf_v2',
        jsonEncode([info('Other', link.path)]),
      );
      final report = await migrate();
      expect(report.hasRetryableFailures, isTrue);
      expect(await db.booksDao.getAllBooks(), isEmpty);
      expect(await external.readAsString(), 'Outside.');
    },
  );

  Future<File> incomplete() async {
    final missing = File(p.join(legacy.path, 'missing.txt'));
    await prefs.setString(
      'lens_shelf_v2',
      jsonEncode([info('Missing', missing.path)]),
    );
    return missing;
  }

  test(
    'completion in preferences is invalid when the installed SQLite snapshot predates the import',
    () async {
      await File(
        p.join(legacy.path, 'real.txt'),
      ).writeAsString('The original.');
      await prefs.setStringList('companion_known_v1', ['west']);
      await prefs.setString(
        'companion_saved_v1',
        jsonEncode([
          {'word': 'east', 'context': 'The original.', 'translation': '东方'},
        ]),
      );
      final first = await migrate();
      expect(first.newlyMigratedBooks, 1);
      expect(done, isTrue);
      await db.close();
      db = AppDatabase.inMemory();
      importer = ImportService(
        booksDao: db.booksDao,
        storageDirProvider: () async => storage,
      );
      final recovered = await migrate();
      expect(recovered.newlyMigratedBooks, 1);
      expect(recovered.isComplete, isTrue);
      expect((await db.booksDao.getAllBooks()).single.title, 'real');
      expect(await db.vocabDao.getKnownLemmas(), contains('west'));
      expect((await db.vocabDao.getVocabByLemma('east'))!.bookId, isNotEmpty);
      expect((await migrate()).newlyMigratedBooks, 0);
    },
  );

  test(
    'overlapping retries use one pass through the filesystem and one completion',
    () async {
      var scans = 0, committed = 0;
      await File(
        p.join(legacy.path, 'single.txt'),
      ).writeAsString('Read one copy.');
      final service = V1MigrationService(
        importService: importer,
        booksDao: db.booksDao,
        readerDao: db.readerDao,
        vocabDao: db.vocabDao,
        prefs: prefs,
        legacyDirsProvider: () async {
          scans++;
          return [legacy];
        },
      );
      final results = await Future.wait([
        for (var i = 0; i < 8; i++)
          service.runMigration(
            alreadyMigrated: false,
            markMigrated: () async {
              committed++;
            },
          ),
      ]);
      expect(scans, 1);
      expect(committed, 1);
      expect(results.every((r) => r.newlyMigratedBooks == 1), isTrue);
      expect(await db.booksDao.getAllBooks(), hasLength(1));
    },
  );

  test(
    'a failed learning receipt rolls back just the matching review and card',
    () async {
      await incomplete();
      await migrate();
      await prefs.setString(
        'companion_saved_v1',
        jsonEncode([
          {'word': 'west', 'translation': '西'},
        ]),
      );
      await db.customStatement('''
      CREATE TRIGGER reject_receipt BEFORE INSERT ON v1_migration_history
      BEGIN SELECT RAISE(ABORT,'full'); END
    ''');
      final failed = await migrate();
      expect(
        failed.retryableFailures.map((f) => f.key),
        contains('legacy-vocabulary'),
      );
      expect(await db.vocabDao.getVocabByLemma('west'), isNull);
      expect(await db.select(db.reviewStates).get(), isEmpty);
      await db.customStatement('DROP TRIGGER reject_receipt');
      expect((await migrate()).migratedVocabCount, 1);
      expect(await db.select(db.reviewStates).get(), hasLength(1));
    },
  );

  test(
    'a refused ledger write cannot be mistaken for a saved migration',
    () async {
      final denied = _RejectedLedger();
      final service = V1MigrationService(
        importService: importer,
        prefs: denied,
        legacyDirsProvider: () async => [legacy],
      );
      await expectLater(
        service.runMigration(
          alreadyMigrated: false,
          markMigrated: () async {
            done = true;
          },
        ),
        throwsStateError,
      );
      expect(done, isFalse);
      expect(denied.reloadCalled, isTrue);
      expect(denied.cache, isNull);
    },
  );

  test(
    'a malformed ledger never gets overwritten with empty completion',
    () async {
      await prefs.setString(kV1MigrationLedgerPrefsKey, '{broken');
      done = true;
      await expectLater(migrate(), throwsFormatException);
      expect(prefs.get(kV1MigrationLedgerPrefsKey), '{broken');
      expect(await db.booksDao.getAllBooks(), isEmpty);
    },
  );

  test(
    'retry never recreates a user-deleted book while other files are unresolved',
    () async {
      final missing = await incomplete();
      final original = await File(
        p.join(legacy.path, 'copied.txt'),
      ).writeAsString('First book.');
      final first = await migrate();
      expect(first.hasRetryableFailures, isTrue);
      final id = (await db.booksDao.getAllBooks()).single.id;
      await db.booksDao.deleteBookCascade(id);
      final retry = await migrate();
      expect(retry.newlyMigratedBooks, 0);
      expect(await db.booksDao.getAllBooks(), isEmpty);
      expect(await original.readAsString(), 'First book.');
      await missing.writeAsString('A new book.');
      expect((await migrate()).newlyMigratedBooks, 1);
      expect((await db.booksDao.getAllBooks()).single.title, 'Missing');
      expect(done, isTrue);
    },
  );

  test(
    'a retry never recreates removed cards, contexts or a forgotten known word',
    () async {
      final missing = await incomplete();
      await prefs.setStringList('companion_known_v1', ['blue']);
      await prefs.setString(
        'companion_saved_v1',
        jsonEncode([
          {'word': 'road', 'translation': '路', 'context': 'Along the road.'},
          {
            'word': 'bank',
            'translation': '岸',
            'context': 'They met at the bank.',
          },
          {'word': 'sky', 'translation': '天空', 'context': 'Look at the sky.'},
        ]),
      );
      expect((await migrate()).migratedVocabCount, 3);
      await db.vocabDao.unmarkWordKnown('blue');
      final road = (await db.vocabDao.getVocabByLemma('road'))!;
      await db.vocabDao.deleteVocabEntry(road.id);
      final bank = (await db.vocabDao.getVocabByLemma('bank'))!;
      final old = (await db.vocabDao.getContextsForVocab(bank.id)).single;
      await db.vocabDao.deleteVocabContext(vocabId: bank.id, contextId: old.id);
      await missing.writeAsString(
        'Along the road. They met at the bank. Look at the sky.',
      );
      expect((await migrate()).isComplete, isTrue);
      expect(await db.vocabDao.getVocabByLemma('road'), isNull);
      expect(await db.vocabDao.getContextsForVocab(bank.id), isEmpty);
      expect(await db.vocabDao.getKnownLemmas(), isNot(contains('blue')));
      // The surviving pending example can still acquire its new source.
      final sky = (await db.vocabDao.getVocabByLemma('sky'))!;
      final book = (await db.booksDao.getAllBooks()).single;
      expect(sky.bookId, book.id);
      expect(sky.paragraphId, book.progressParagraphId);
    },
  );

  test(
    'a missing file in an old iOS container recovers after another container move',
    () async {
      final source = await File(
        p.join(legacy.path, 'one.txt'),
      ).writeAsString('');
      await prefs.setString(
        'lens_shelf_v2',
        jsonEncode([
          info('Recovered', '/previous/Lingfer/ImportedBooks/one.txt'),
        ]),
      );
      expect((await migrate()).hasRetryableFailures, isTrue);
      final moved = await Directory(
        p.join(parent.path, 'New', 'Lingfer', 'ImportedBooks'),
      ).create(recursive: true);
      await source.rename(p.join(moved.path, 'one.txt'));
      await File(
        p.join(moved.path, 'one.txt'),
      ).writeAsString('Recovered text.');
      final report = await migrate(dirs: [moved]);
      expect(report.retryableFailures, isEmpty);
      expect(report.totalVerifiedBooks, 1);
      expect(report.isComplete, isTrue);
    },
  );

  test(
    'a legacy scan never discards the line that looks like a chapter title',
    () async {
      await File(p.join(legacy.path, 'book.lingfer_scan.json')).writeAsString(
        jsonEncode({
          'title': 'Scanned',
          'pages': [
            {
              'cache': {'rawText': 'Chapter 1\nFirst sentence.'},
            },
          ],
        }),
      );
      expect((await migrate()).newlyMigratedBooks, 1);
      final id = (await db.booksDao.getAllBooks()).single.id;
      final lines = await db.readerDao.rangeForBook(id, 0, 5);
      expect(
        lines.map((l) => l.content).join(' '),
        'Chapter 1 First sentence.',
      );
    },
  );
}
