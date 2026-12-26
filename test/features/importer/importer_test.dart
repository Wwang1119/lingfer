import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:fast_gbk/fast_gbk.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/storage/book_storage_paths.dart';
import 'package:lingfer/features/importer/data/epub_importer.dart';
import 'package:lingfer/features/importer/data/import_service.dart';
import 'package:lingfer/features/importer/data/incoming_file_service.dart';
import 'package:lingfer/features/importer/data/txt_importer.dart';
import 'package:lingfer/features/library/ui/bookshelf_sheets.dart';
import 'package:lingfer/shared/widgets/generated_book_cover.dart';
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

  test('Phase B: SHA-256 deduplicates repeated open-with imports, preserves progress, and rejects .docx', () async {
    final pdfBytes = Uint8List.fromList(
      latin1.encode('''%PDF-1.4
1 0 obj << /Type /Catalog /Pages 2 0 R >> endobj
BT (Attention Is All You Need introduces transformer self-attention architectures.) Tj ET
%%EOF'''),
    );
    final incomingPdf = File(p.join(tempDir.path, 'temp_1.pdf'));
    await incomingPdf.writeAsBytes(pdfBytes, flush: true);

    final incomingSvc = IncomingFileService(
      importService: importService,
      stagingDirectory: () async => tempDir,
    );
    addTearDown(incomingSvc.dispose);

    final outcomes = <IncomingFileOutcome>[];
    incomingSvc.outcomes.listen(outcomes.add);

    await incomingSvc.handleRawEvent(<String, dynamic>{
      'path': incomingPdf.path,
      'displayName': 'Attention Is All You Need',
      'extension': '.pdf',
    });
    expect(outcomes, hasLength(1));
    final firstId = (outcomes.first as IncomingBookReady).bookId;
    final firstBook = await db.booksDao.getBookById(firstId);
    expect(firstBook?.title, 'Attention Is All You Need');

    // Simulate reading progress at 60%
    await db.booksDao.updateReadingProgress(
      bookId: firstId,
      paragraphId: 'saved-para-9',
      progressPercent: 0.6,
      openedAt: DateTime.utc(2026, 12, 5, 12),
    );

    // Second open-with of identical PDF content -> deduplicates & preserves progress!
    final incomingPdf2 = File(p.join(tempDir.path, 'temp_2.pdf'));
    await incomingPdf2.writeAsBytes(pdfBytes, flush: true);
    await incomingSvc.handleRawEvent(<String, dynamic>{
      'path': incomingPdf2.path,
      'displayName': 'Attention Is All You Need (1)',
      'extension': '.pdf',
    });
    expect(outcomes, hasLength(2));
    expect((outcomes[1] as IncomingBookReady).bookId, firstId);
    expect(await db.booksDao.getAllBooks(), hasLength(1));
    expect((await db.booksDao.getBookById(firstId))?.progressPercent, 0.6);

    // Sending a .docx (ZIP with word/document.xml) rejects cleanly with message
    final docxZip = Archive()
      ..addFile(ArchiveFile('word/document.xml', 12, utf8.encode('<w:document/>')));
    final docxBytes = Uint8List.fromList(ZipEncoder().encode(docxZip)!);
    expect(detectSupportedDocumentFormat(docxBytes, fileName: 'essay.docx'), isNull);

    final docxFile = File(p.join(tempDir.path, 'essay.docx'));
    await docxFile.writeAsBytes(docxBytes, flush: true);
    await incomingSvc.handleRawEvent(<String, dynamic>{
      'path': docxFile.path,
      'displayName': 'essay',
    });
    expect(outcomes.last, isA<IncomingFileRejected>());
  });

  test('Phase D: book rename syncs vocab source, filter separates catalog vs imported, and cloth cover maps 6 palettes', () async {
    final now = DateTime.utc(2026, 12, 6, 1);
    final epubBytes = _buildSyntheticEpub(
      title: 'The Gift of the Magi',
      author: 'O. Henry',
      chapterCount: 1,
      paragraphsPerChapter: 2,
    );
    final catalogBookId = await importService.importEpubBytes(
      bytes: epubBytes,
      overrideTitle: 'The Gift of the Magi',
      overrideAuthor: 'O. Henry',
      sourceType: 'catalog',
    );

    final txtFile = File(p.join(tempDir.path, 'draft_paper.txt'));
    await txtFile.writeAsString('Chapter 1\n\nTransformer attention mechanism.');
    final importedBookId = await importService.importFromFile(txtFile);

    // Save vocab from imported book, then rename imported book -> vocab source updates live!
    await db.vocabDao.addVocabEntryWithInitialReview(
      entry: VocabEntriesCompanion.insert(
        id: 'v-rename-1',
        lemma: 'transformer',
        surface: 'Transformer',
        sentence: 'Transformer attention mechanism.',
        bookId: importedBookId,
        paragraphId: 'p0',
        dictSense: '变换器',
        contextSense: 'Transformer模型',
        createdAt: now,
      ),
      initialReview: ReviewStatesCompanion.insert(
        vocabId: 'v-rename-1',
        ease: 2.5,
        intervalDays: 0,
        repetitions: 0,
        dueAt: now,
      ),
    );

    await db.booksDao.updateBookMetadata(
      bookId: importedBookId,
      title: 'Attention Is All You Need',
      author: 'Vaswani et al.',
    );

    final vocabSource = await db.vocabDao.getVocabWithSourceByLemma('transformer');
    expect(vocabSource?.bookTitle, 'Attention Is All You Need');

    final allBooks = await db.booksDao.getAllBooks();
    final importedOnly = filterAndSortBooks(
      books: allBooks,
      filter: BookshelfFilter.imported,
      sort: BookshelfSort.titleAz,
    );
    final catalogOnly = filterAndSortBooks(
      books: allBooks,
      filter: BookshelfFilter.catalog,
      sort: BookshelfSort.titleAz,
    );
    expect(importedOnly.map((b) => b.id), <String>[importedBookId]);
    expect(catalogOnly.map((b) => b.id), <String>[catalogBookId]);

    // Clothbound cover deterministically maps across multiple hues
    final colors = <String>[
      'Attention Is All You Need',
      'Pride and Prejudice',
      'The Gift of the Magi',
      'Sherlock Holmes',
      'Walden',
      'On Liberty',
    ].map(GeneratedBookCover.resolveClothColor).toSet();
    expect(colors.length, greaterThanOrEqualTo(3));
  });

  test('Relative book & cover paths are persisted in SQLite and survive container directory relocation', () async {
    final containerA = Directory(p.join(tempDir.path, 'container_uuid_a', 'LingferV2', 'Books'));
    final containerB = Directory(p.join(tempDir.path, 'container_uuid_b', 'LingferV2', 'Books'));
    var activeDir = containerA;

    final relImportSvc = ImportService(
      booksDao: db.booksDao,
      storageDirProvider: () async => activeDir,
    );

    final txtSource = File(p.join(tempDir.path, 'notes.txt'));
    await txtSource.writeAsString('Chapter 1\n\nRelative path persistence verification.');
    final bookId = await relImportSvc.importFromFile(txtSource);

    final stored = await db.booksDao.getBookById(bookId);
    expect(stored, isNotNull);
    // Stored SQLite path must be strictly relative (no leading '/' or container UUID)
    expect(p.isAbsolute(stored!.filePath), isFalse);
    expect(stored.filePath, '$bookId.txt');
    expect(BookStoragePaths.resolveFile(stored.filePath)?.existsSync(), isTrue);

    // Simulate iOS app update rotating sandbox container UUID from containerA -> containerB
    await containerB.parent.create(recursive: true);
    await containerA.rename(containerB.path);
    activeDir = containerB;
    BookStoragePaths.setBooksRootPath(containerB.path);

    final resolvedAfterRotation = BookStoragePaths.resolveFile(stored.filePath);
    expect(resolvedAfterRotation, isNotNull);
    expect(resolvedAfterRotation!.existsSync(), isTrue);
    expect(resolvedAfterRotation.path, p.join(containerB.path, '$bookId.txt'));

    // Also verify legacy absolute path normalization in generateMissingCoversInBackground
    await db.booksDao.updateBookStoragePaths(
      bookId: bookId,
      filePath:
          '/var/mobile/Containers/Data/Application/OLD-UUID/Library/Application Support/LingferV2/Books/$bookId.txt',
    );
    await relImportSvc.generateMissingCoversInBackground();
    final migrated = await db.booksDao.getBookById(bookId);
    expect(migrated!.filePath, '$bookId.txt');

    // Deleting book removes physical file from relocated containerB
    await relImportSvc.deleteBookAndFiles(migrated);
    expect(resolvedAfterRotation.existsSync(), isFalse);
  });
}
