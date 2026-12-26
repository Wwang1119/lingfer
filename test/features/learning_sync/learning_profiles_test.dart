import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/storage/book_storage_paths.dart';
import 'package:lingfer/features/importer/data/import_service.dart';
import 'package:lingfer/features/learning_sync/data/learning_profiles.dart';
import 'package:lingfer/features/learning_sync/domain/sync_models.dart';
import 'package:path/path.dart' as p;

import 'learning_journal_test.dart' show date, save;

void main() {
  late Directory temp;
  late LearningProfiles profiles;
  late AppDatabase guest;
  late ImportService importer;
  late File source;
  final first = profileDigest('https://accounts.example', 'reader');
  final second = profileDigest('https://test.example', 'reader');
  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    temp = Directory.systemTemp.createTempSync('learning_profiles_');
    final root = Directory(p.join(temp.path, 'Books'))..createSync();
    BookStoragePaths.setBooksRootPath(root.path);
    profiles = LearningProfiles(root);
    guest = AppDatabase.inMemory();
    importer = ImportService(
      booksDao: guest.booksDao,
      storageDirProvider: () async => root,
    );
    source = File(p.join(temp.path, 'original.txt'))
      ..writeAsStringSync('The river bank is green.\nAnother passage here.');
  });
  tearDown(() async {
    await guest.close();
    await temp.delete(recursive: true);
  });

  test(
    'explicit guest copy excludes AI and never shares mutable files, even when both editions have the same UUID',
    () async {
      final id = await importer.importFromFile(source);
      final original = (await guest.booksDao.getBookById(id))!;
      await guest.customStatement(
        'CREATE TABLE v1_migration_history (marker TEXT)',
      );
      await guest.customStatement(
        "INSERT INTO v1_migration_history VALUES ('guest only')",
      );
      await save(guest);
      await guest.vocabDao.putCachedAiResponse(
        key: 'private',
        jsonValue: 'not copied',
        createdAt: date,
      );
      await profiles.prepare(
        guest: guest,
        owner: first,
        copyGuest: true,
        check: () {},
      );
      await profiles.prepare(
        guest: guest,
        owner: second,
        copyGuest: false,
        check: () {},
      );
      final a = profiles.open(first), b = profiles.open(second);
      addTearDown(a.close);
      addTearDown(b.close);
      expect(await a.vocabDao.getVocabByLemma('bank'), isNotNull);
      expect(await b.vocabDao.getVocabByLemma('bank'), isNull);
      expect(await b.booksDao.getAllBooks(), isEmpty);
      expect(await a.vocabDao.getCachedAiResponse('private'), isNull);
      const query =
          "SELECT 1 FROM sqlite_master WHERE name='v1_migration_history'";
      expect(await a.customSelect(query).get(), isEmpty);
      expect(await guest.customSelect(query).get(), hasLength(1));
      expect(await guest.vocabDao.getCachedAiResponse('private'), 'not copied');
      final copy = (await a.booksDao.getBookById(id))!;
      expect(copy.filePath, 'profiles/$first/books/$id.txt');
      expect(original.filePath, '$id.txt');
      final local = BookStoragePaths.resolveFile(copy.filePath)!;
      expect(await local.readAsString(), await source.readAsString());
      final scoped = ImportService(
        booksDao: a.booksDao,
        storageDirProvider: () async => profiles.root,
        profile: first,
      );
      await scoped.deleteBookAndFiles(copy);
      expect(await local.exists(), isFalse);
      expect(
        await BookStoragePaths.resolveFile(original.filePath)!.exists(),
        isTrue,
      );
      expect(await source.exists(), isTrue);
      final nextId = await scoped.importFromFile(source);
      final next = (await a.booksDao.getBookById(nextId))!;
      expect(next.filePath, 'profiles/$first/books/$nextId.txt');
      expect(
        await BookStoragePaths.resolveFile(next.filePath)!.exists(),
        isTrue,
      );
      await importer.deleteBookAndFiles(original);
      expect(
        await BookStoragePaths.resolveFile(next.filePath)!.exists(),
        isTrue,
      );
      expect(await source.exists(), isTrue);
      await expectLater(
        profiles.prepare(
          guest: a,
          owner: second,
          copyGuest: true,
          check: () {},
        ),
        throwsA(isA<SyncFailure>()),
      );
    },
  );

  test(
    'a linked account folder cannot redirect a copy into another shelf',
    () async {
      await profiles.prepare(
        guest: guest,
        owner: first,
        copyGuest: false,
        check: () {},
      );
      final linked = Link(profiles.directory(second).path);
      await linked.create(profiles.directory(first).path);
      expect(() => profiles.exists(second), throwsA(SyncFailure.unauthorized));
      await expectLater(
        profiles.prepare(
          guest: guest,
          owner: second,
          copyGuest: false,
          check: () {},
        ),
        throwsA(SyncFailure.unauthorized),
      );
      expect(profiles.exists(first), isTrue);
    },
  );

  test(
    'incomplete copies and revoked consent never publish a partial profile',
    () async {
      final id = await importer.importFromFile(source);
      final original = (await guest.booksDao.getBookById(id))!;
      await BookStoragePaths.resolveFile(original.filePath)!.delete();
      await expectLater(
        profiles.prepare(
          guest: guest,
          owner: first,
          copyGuest: true,
          check: () {},
        ),
        throwsA(isA<SyncFailure>()),
      );
      expect(profiles.exists(first), isFalse);
      expect(await guest.booksDao.getBookById(id), isNotNull);
      var checks = 0;
      await expectLater(
        profiles.prepare(
          guest: guest,
          owner: first,
          copyGuest: false,
          check: () {
            if (++checks > 1) throw SyncFailure.stopped;
          },
        ),
        throwsA(isA<SyncFailure>()),
      );
      expect(profiles.exists(first), isFalse);
      expect(profiles.directory(first).parent.listSync(), isEmpty);
      expect(() => profiles.open('../../wrong'), throwsA(isA<SyncFailure>()));
      expect(await source.exists(), isTrue);
    },
  );
}
