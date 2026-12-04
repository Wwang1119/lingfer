import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:fast_gbk/fast_gbk.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/features/importer/data/epub_importer.dart';
import 'package:lingfer/features/importer/data/import_service.dart';
import 'package:lingfer/features/importer/data/txt_importer.dart';
import 'package:path/path.dart' as p;

Uint8List _buildSyntheticEpub({
  required String title,
  required String author,
  required int chapterCount,
  required int paragraphsPerChapter,
}) {
  final archive = Archive();

  void addStringFile(String path, String content) {
    final bytes = utf8.encode(content);
    archive.addFile(ArchiveFile(path, bytes.length, bytes));
  }

  addStringFile('mimetype', 'application/epub+zip');
  addStringFile(
    'META-INF/container.xml',
    '''<?xml version="1.0" encoding="UTF-8"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
  </rootfiles>
</container>''',
  );

  final manifestBuf = StringBuffer()
    ..writeln(
      '    <item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/>',
    );
  final spineBuf = StringBuffer();
  final navPointsBuf = StringBuffer();
  for (var c = 1; c <= chapterCount; c++) {
    manifestBuf.writeln(
      '    <item id="ch$c" href="ch$c.xhtml" media-type="application/xhtml+xml"/>',
    );
    spineBuf.writeln('    <itemref idref="ch$c"/>');
    navPointsBuf.writeln('''
    <navPoint id="navPoint-$c" playOrder="$c">
      <navLabel><text>Chapter $c</text></navLabel>
      <content src="ch$c.xhtml"/>
    </navPoint>''');

    final bodyBuf = StringBuffer()..writeln('<h1>Chapter $c</h1>');
    for (var i = 1; i <= paragraphsPerChapter; i++) {
      bodyBuf.writeln(
        '<p>Paragraph $i of chapter $c explores ubiquitous literary themes in classic English prose.</p>',
      );
    }
    addStringFile(
      'OEBPS/ch$c.xhtml',
      '''<?xml version="1.0" encoding="UTF-8"?>
<html xmlns="http://www.w3.org/1999/xhtml">
<head><title>Chapter $c</title></head>
<body>
$bodyBuf
</body>
</html>''',
    );
  }

  addStringFile(
    'OEBPS/toc.ncx',
    '''<?xml version="1.0" encoding="UTF-8"?>
<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1">
  <head><meta name="dtb:uid" content="urn:uuid:12345678-1234-1234-1234-123456789abc"/></head>
  <docTitle><text>$title</text></docTitle>
  <navMap>
$navPointsBuf
  </navMap>
</ncx>''',
  );

  addStringFile(
    'OEBPS/content.opf',
    '''<?xml version="1.0" encoding="UTF-8"?>
<package xmlns="http://www.idpf.org/2007/opf" unique-identifier="BookId" version="2.0">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:title>$title</dc:title>
    <dc:creator>$author</dc:creator>
    <dc:language>en</dc:language>
    <dc:identifier id="BookId">urn:uuid:12345678-1234-1234-1234-123456789abc</dc:identifier>
  </metadata>
  <manifest>
$manifestBuf
  </manifest>
  <spine toc="ncx">
$spineBuf
  </spine>
</package>''',
  );

  final encoded = ZipEncoder().encode(archive);
  return Uint8List.fromList(encoded!);
}

void main() {
  late AppDatabase db;
  late Directory tempDir;
  late ImportService importService;

  setUp(() async {
    db = AppDatabase.inMemory();
    tempDir = await Directory.systemTemp.createTemp('lingfer_import_test_');
    importService = ImportService(
      booksDao: db.booksDao,
      storageDirProvider: () async => Directory(p.join(tempDir.path, 'storage')),
    );
  });

  tearDown(() async {
    await db.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('UTF-8 and GBK TXT files parse chapters and paragraphs cleanly', () {
    const utf8Text = '''
Chapter 1

It is a truth universally acknowledged, that a single man in possession of a good fortune, must be in want of a wife.

However little known the feelings or views of such a man may be on his first entering a neighbourhood.

Chapter 2

Mr. Bennet was among the earliest of those who waited on Mr. Bingley.
''';
    final parsedUtf8 = TxtImporter.parseBytes(
      Uint8List.fromList(utf8.encode(utf8Text)),
      fallbackTitle: 'Pride and Prejudice',
    );
    expect(parsedUtf8.chapters, hasLength(2));
    expect(parsedUtf8.chapters.first.title, 'Chapter 1');
    expect(
      parsedUtf8.chapters.first.paragraphs.first,
      startsWith('It is a truth universally acknowledged'),
    );
    expect(parsedUtf8.totalParagraphCount, 3);

    final gbkBytes = Uint8List.fromList(
      gbk.encode('第1章\n\n这是兼容 GBK 编码导出的英文学习讲义段落。\n\nThe quick brown fox jumps.'),
    );
    final parsedGbk = TxtImporter.parseBytes(
      gbkBytes,
      fallbackTitle: 'GBK Notes',
    );
    expect(parsedGbk.chapters, hasLength(1));
    expect(parsedGbk.chapters.single.paragraphs.first, contains('GBK'));
  });

  test('500-page EPUB imports into SQLite under 3 seconds and cleans up on delete', () async {
    // 25 chapters * 60 paragraphs = 1,500 paragraphs (~500 pages)
    final epubBytes = _buildSyntheticEpub(
      title: 'Gutenberg Collected Essays',
      author: 'Public Domain Author',
      chapterCount: 25,
      paragraphsPerChapter: 60,
    );
    final epubFile = File(p.join(tempDir.path, 'essays_500p.epub'));
    await epubFile.writeAsBytes(epubBytes, flush: true);

    final parsedDirect = await EpubImporter.parseBytes(epubBytes);
    expect(parsedDirect.title, 'Gutenberg Collected Essays');
    expect(parsedDirect.chapters, hasLength(25));

    final sw = Stopwatch()..start();
    final bookId = await importService.importFromFile(epubFile);
    sw.stop();

    expect(sw.elapsedMilliseconds, lessThan(3000));
    final storedBook = await db.booksDao.getBookById(bookId);
    expect(storedBook, isNotNull);
    // 25 chapters * (1 heading + 60 body paragraphs) = 1,525 paragraphs
    expect(await db.readerDao.countParagraphsForBook(bookId), 25 * 61);

    await importService.deleteBookAndFiles(storedBook!);
    expect(await db.booksDao.getBookById(bookId), isNull);
    expect(await db.readerDao.countParagraphsForBook(bookId), 0);
  });
}
