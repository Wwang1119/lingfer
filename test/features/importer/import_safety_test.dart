import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/storage/book_storage_paths.dart';
import 'package:lingfer/features/importer/data/import_service.dart';
import 'package:path/path.dart' as p;

void main() {
  late AppDatabase db;
  late Directory parent;
  late Directory storage;
  late ImportService importer;
  late File source;
  setUp(() async {
    db = AppDatabase.inMemory();
    parent = await Directory.systemTemp.createTemp('lingfer_atomic_');
    storage = await Directory(p.join(parent.path, 'books')).create();
    importer = ImportService(
      booksDao: db.booksDao,
      storageDirProvider: () async => storage,
    );
    source = await File(
      p.join(parent.path, 'original.txt'),
    ).writeAsString('Chapter 1\n\nThis is a test passage.');
  });
  tearDown(() async {
    await db.close();
    await parent.delete(recursive: true);
  });

  test(
    'simultaneous file and catalog imports share one copy and one set of paragraphs',
    () async {
      final bytes = await source.readAsBytes();
      final ids = await Future.wait([
        for (var i = 0; i < 6; i++)
          i.isEven
              ? importer.importFromFile(source)
              : importer.importTextBytes(
                  bytes: bytes,
                  title: 'Duplicate',
                  author: 'Sample',
                ),
      ]);
      expect(ids.toSet(), hasLength(1));
      expect(await db.booksDao.getAllBooks(), hasLength(1));
      expect(await db.readerDao.countParagraphsForBook(ids.first), 1);
      expect(storage.listSync(), hasLength(1));
      final book = (await db.booksDao.getAllBooks()).single;
      await importer.deleteBookAndFiles(book);
      expect(storage.listSync(), isEmpty);
      expect(await source.readAsBytes(), bytes);
    },
  );

  test(
    'failed SQLite write rolls back book, content and files and can retry',
    () async {
      await db.customStatement(
        "CREATE TRIGGER reject_insert BEFORE INSERT ON paragraphs BEGIN SELECT RAISE(ABORT, 'synthetic failure'); END",
      );
      await expectLater(
        importer.importFromFile(source),
        throwsA(isA<Exception>()),
      );
      expect(storage.listSync(), isEmpty);
      expect(await db.booksDao.getAllBooks(), isEmpty);
      expect(await db.select(db.chapters).get(), isEmpty);
      expect(await db.select(db.paragraphs).get(), isEmpty);
      expect(await source.exists(), isTrue);
      await db.customStatement('DROP TRIGGER reject_insert');
      expect(await importer.importFromFile(source), isNotEmpty);
    },
  );

  test('cancellation during save never exposes a partial book', () async {
    var checkedAfterWrite = 0;
    await expectLater(
      importer.importTextBytes(
        bytes: Uint8List.fromList(
          utf8.encode('This one will be cancelled during the transaction.'),
        ),
        title: 'Test',
        author: 'A',
        cancelled: () {
          if (storage.listSync().isNotEmpty) checkedAfterWrite++;
          return checkedAfterWrite >= 3;
        },
      ),
      throwsA(isA<ImportCancelled>()),
    );
    expect(checkedAfterWrite, 3);
    expect(await db.booksDao.getAllBooks(), isEmpty);
    expect(await db.select(db.paragraphs).get(), isEmpty);
    expect(storage.listSync(), isEmpty);
  });

  test(
    'deleting a legacy or edited record cannot remove unrelated files',
    () async {
      final other = await File(
        p.join(storage.path, 'other.txt'),
      ).writeAsString('A different book');
      for (final candidate in [
        source.path,
        '../original.txt',
        'LingferV2/Books/../original.txt',
        'other.txt',
      ]) {
        final id = await importer.importFromFile(source);
        await db.booksDao.updateBookStoragePaths(
          bookId: id,
          filePath: candidate,
          coverPath: source.path,
          updateCover: true,
        );
        await importer.deleteBookAndFiles((await db.booksDao.getBookById(id))!);
        expect(await source.exists(), isTrue);
        expect(await other.exists(), isTrue);
      }
      expect(BookStoragePaths.resolvePath('../original.txt'), isNull);
      expect(
        BookStoragePaths.resolvePath('LingferV2/Books/../original.txt'),
        isNull,
      );
    },
  );
}
