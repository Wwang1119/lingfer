import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/errors/app_error.dart';
import 'package:lingfer/features/importer/data/import_service.dart';
import 'package:lingfer/features/importer/data/incoming_file_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late Directory root, staging;
  late IncomingFileService inbox;
  late List<IncomingFileOutcome> events;
  setUp(() async {
    db = AppDatabase.inMemory();
    root = await Directory.systemTemp.createTemp('lingfer-incoming-');
    staging = await Directory('${root.path}/incoming_imports').create();
    inbox = IncomingFileService(
      stagingDirectory: () async => staging,
      importService: ImportService(
        booksDao: db.booksDao,
        storageDirProvider: () async => Directory('${root.path}/books'),
      ),
    );
    events = [];
    inbox.outcomes.listen(events.add);
  });
  tearDown(() async {
    inbox.dispose();
    await db.close();
    await root.delete(recursive: true);
  });

  test(
    'incoming events cannot read or delete originals, nested directories or links',
    () async {
      final original = await File(
        '${root.path}/document.txt',
      ).writeAsString('My own file.');
      final link = await Link('${staging.path}/link.txt').create(original.path);
      final child = await Directory('${staging.path}/subfolder').create();
      final nested = await File(
        '${child.path}/sample.txt',
      ).writeAsString('Nested original.');
      for (final path in [
        original.path,
        link.path,
        nested.path,
        '${staging.path}/../document.txt',
        null,
        42,
      ]) {
        await inbox.handleRawEvent({'path': path});
      }
      await Future<void>.delayed(Duration.zero);
      expect(events.whereType<IncomingFileRejected>(), hasLength(6));
      expect(await db.booksDao.getAllBooks(), isEmpty);
      expect(await original.readAsString(), 'My own file.');
      expect(await nested.exists(), isTrue);
      expect(await link.exists(), isTrue);
    },
  );

  test(
    'warm shares queue in order, recover from malformed events and clean up their own copies',
    () async {
      final files = [
        for (final key in ['first', 'bad', 'second'])
          await File(
            '${staging.path}/$key.txt',
          ).writeAsString(key == 'bad' ? '\u0000' : 'Text number $key.'),
      ];
      await Future.wait([
        for (final f in files)
          inbox.handleRawEvent({
            'path': f.path,
            'displayName': '\u202eTest\n ${f.uri.pathSegments.last}',
          }),
      ]);
      expect(events, [
        isA<IncomingBookReady>(),
        isA<IncomingFileRejected>(),
        isA<IncomingBookReady>(),
      ]);
      final id = (events.first as IncomingBookReady).bookId;
      expect((await db.booksDao.getBookById(id))?.title, 'Test first.txt');
      expect(await db.booksDao.getAllBooks(), hasLength(2));
      expect(staging.listSync(), isEmpty);
    },
  );

  test(
    'dispose while a share is queued suppresses callbacks and removes only the staged copy',
    () async {
      final file = await File(
        '${staging.path}/book.txt',
      ).writeAsString('Pending book.');
      final pending = inbox.handleRawEvent({'path': file.path});
      inbox.dispose();
      await pending;
      expect(events, isEmpty);
      expect(await file.exists(), isFalse);
      expect(await db.booksDao.getAllBooks(), isEmpty);
    },
  );

  test(
    'unsupported archives are rejected before document parsing, including immediate byte imports',
    () async {
      final content = 'application/epub+zip'.codeUnits;
      final package = Archive()
        ..addFile(ArchiveFile('mimetype', content.length, content))
        ..addFile(ArchiveFile('word/document.xml', 3, [1, 2, 3]));
      final file = await File(
        '${root.path}/not-epub.epub',
      ).writeAsBytes(ZipEncoder().encode(package)!);
      final bytes = await file.readAsBytes();
      expect(detectSupportedDocumentFormat(bytes, fileName: file.path), isNull);
      final importer = ImportService(
        booksDao: db.booksDao,
        storageDirProvider: () async => staging,
      );
      await expectLater(
        importer.importEpubBytes(bytes: bytes),
        throwsA(isA<LingferError>()),
      );
      await expectLater(
        importer.importFromFile(file),
        throwsA(isA<LingferError>()),
      );
      expect(await file.exists(), isTrue);
      expect(staging.listSync(), isEmpty);
      expect(await db.booksDao.getAllBooks(), isEmpty);
    },
  );
}
