import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:fast_gbk/fast_gbk.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/errors/app_error.dart';
import 'package:lingfer/core/storage/book_storage_paths.dart';
import 'package:lingfer/features/importer/data/import_service.dart';
import 'package:lingfer/features/importer/data/txt_importer.dart';

Uint8List _utf16(String text, Endian order) {
  final data = ByteData((text.length + 1) * 2)..setUint16(0, 0xfeff, order);
  for (var i = 0; i < text.length; i++) {
    data.setUint16(i * 2 + 2, text.codeUnitAt(i), order);
  }
  return data.buffer.asUint8List();
}

void main() {
  const input =
      'A preface.\rChapter I\rThe first paragraph\rcontinues here.\r\n\r\nSecond paragraph.\n'
      'chapter ii — A walk\nBody in chapter 2.\n第 ３ 章  新章\n第三章正文。\n'
      'Book I read last year.\nThe manual explains %PDF-1.7 headers.';
  final expected = [
    'A preface.',
    'The first paragraph continues here.',
    'Second paragraph.',
    'Body in chapter 2.',
    '第三章正文。 Book I read last year. The manual explains %PDF-1.7 headers.',
  ];
  for (final (label, bytes) in [
    ('UTF-8', utf8.encode(input)),
    ('GBK', Uint8List.fromList(gbk.encode(input))),
    ('UTF-16LE', _utf16(input, Endian.little)),
    ('UTF-16BE', _utf16(input, Endian.big)),
  ]) {
    test(
      '$label preserves the first line, the first body paragraph, CR, and adjacent headings',
      () {
        expect(
          detectSupportedDocumentFormat(bytes, fileName: 'sample.TXT'),
          '.txt',
        );
        final parsed = TxtImporter.parseBytes(bytes, fallbackTitle: 'Test');
        expect(parsed.chapters.map((ch) => ch.title), [
          'Preface',
          'Chapter I',
          'chapter ii — A walk',
          '第 ３ 章  新章',
        ]);
        expect(parsed.chapters.expand((ch) => ch.paragraphs), expected);
      },
    );
  }

  test(
    'UTF-16 source units and supplementary characters survive both byte orders',
    () {
      const text = '月と兎。A fox 🦊 and 👩🏽‍💻.';
      for (final endian in [Endian.little, Endian.big]) {
        final bytes = _utf16(text, endian);
        expect(TxtImporter.decodeTextBytes(bytes), text);
      }
    },
  );

  test(
    'truncated surrogates, UTF-32 and binary data fail without substituting invented text',
    () {
      for (final codes in [
        [0xff, 0xfe, 65],
        [0xff, 0xfe, 0, 0, 65, 0, 0, 0],
        [0, 0, 0xfe, 0xff, 0, 0, 0, 65],
        [0xfe, 0xff, 0xd8, 0, 0, 65],
        [0xfe, 0xff, 0xdc, 0],
        [0xfe, 0xff, 0xd8, 0],
        [0xef, 0xbb, 0xbf, 0x80],
        [65, 0, 66],
        [...List.filled(8200, 65), 0, 66],
      ]) {
        final bytes = Uint8List.fromList(codes);
        expect(
          () => TxtImporter.parseBytes(bytes, fallbackTitle: 'Binary'),
          throwsA(isA<LingferError>()),
        );
      }
      expect(
        detectSupportedDocumentFormat(
          utf8.encode('\ufeff \n%PDF-1.7'),
          fileName: 'mislabeled.txt',
        ),
        '.pdf',
      );
    },
  );

  test('plain text without headings keeps the 50-paragraph split', () {
    final paragraphs = List.generate(101, (i) => 'Line $i');
    final result = TxtImporter.parseString(
      paragraphs.join('\n\n'),
      fallbackTitle: 'Parts',
    );
    expect(result.chapters.map((ch) => ch.paragraphs.length), [50, 50, 1]);
    expect(result.chapters.expand((ch) => ch.paragraphs), paragraphs);
  });

  group('real file import', () {
    late Directory directory, books;
    late AppDatabase db;
    late ImportService importer;
    setUp(() async {
      db = AppDatabase.inMemory();
      directory = await Directory.systemTemp.createTemp('lingfer_utf');
      books = await Directory('${directory.path}/books').create();
      importer = ImportService(
        booksDao: db.booksDao,
        storageDirProvider: () async => books,
      );
    });
    tearDown(() async {
      await db.close();
      await directory.delete(recursive: true);
    });

    test(
      'the database stores the right ordinal, original bytes, hash and no replacement glyphs',
      () async {
        final bytes = _utf16(input, Endian.little);
        final file = await File(
          '${directory.path}/lecture.TXT',
        ).writeAsBytes(bytes);
        final id = await importer.importFromFile(file);
        final book = (await db.booksDao.getBookById(id))!;
        expect(book.sourceType, 'txt');
        expect(book.contentHash, sha256.convert(bytes).toString());
        expect(
          await BookStoragePaths.resolveFile(book.filePath)!.readAsBytes(),
          bytes,
        );
        expect(await file.readAsBytes(), bytes);
        final paragraphs = await db.readerDao.rangeForBook(id, 0, 100);
        expect(paragraphs.map((p) => p.content), expected);
        expect(paragraphs.map((p) => p.index), [0, 1, 2, 3, 4]);
        final chapters = await db.readerDao.getChaptersForBook(id);
        expect(paragraphs.first.chapterId, chapters.first.id);
        expect(paragraphs[1].chapterId, chapters[1].id);
        expect(await importer.importFromFile(file), id);
        expect(await db.booksDao.getAllBooks(), hasLength(1));
      },
    );

    test(
      'a malformed UTF-16 tail cannot create a shelf row or managed copy',
      () async {
        final file = await File(
          '${directory.path}/broken.txt',
        ).writeAsBytes([0xfe, 0xff, 0, 65, 0xd8, 0]);
        await expectLater(
          importer.importFromFile(file),
          throwsA(isA<LingferError>()),
        );
        expect(await db.booksDao.getAllBooks(), isEmpty);
        expect(await books.list().toList(), isEmpty);
        expect(file.existsSync(), isTrue);
      },
    );

    test(
      'larger text hashes use the exact original even when parsing in a worker',
      () async {
        final bytes = utf8.encode('chapter 1\n${'Long content.\n\n' * 19700}');
        final file = await File(
          '${directory.path}/long.txt',
        ).writeAsBytes(bytes);
        final id = await importer.importFromFile(file);
        expect(
          (await db.booksDao.getBookById(id))!.contentHash,
          sha256.convert(bytes).toString(),
        );
        expect(await db.readerDao.countParagraphsForBook(id), 19700);
      },
    );

    test(
      'cancellation interrupts a streamed PDF digest before starting native extraction',
      () async {
        final source = await File(
          '${directory.path}/test.pdf',
        ).writeAsBytes(utf8.encode('%PDF-1.7\n${'hello.' * 100000}'));
        var checks = 0;
        await expectLater(
          importer.importFromFile(source, cancelled: () => ++checks > 5),
          throwsA(isA<ImportCancelled>()),
        );
        expect(await books.list().toList(), isEmpty);
        expect(source.existsSync(), isTrue);
        expect(await db.booksDao.getAllBooks(), isEmpty);
      },
    );
  });
}
