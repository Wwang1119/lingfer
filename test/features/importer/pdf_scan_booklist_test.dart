import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/errors/app_error.dart';
import 'package:lingfer/features/importer/data/import_service.dart';
import 'package:lingfer/features/importer/data/scan_import_service.dart';
import 'package:lingfer/features/importer/domain/pdf_reflow_engine.dart';
import 'package:lingfer/features/importer/domain/pdf_xy_cut.dart';
import 'package:lingfer/features/library/data/booklist_repository.dart';
import 'package:lingfer/features/reader/domain/pdf_crop_ocr_helper.dart';
import 'package:lingfer/features/reader/domain/pdf_handle_geometry.dart';
import 'package:path/path.dart' as p;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('T4.1 PdfReflowEngine removes headers/page numbers, de-hyphenates, and splits academic sections', () {
    const pages = <String>[
      '''
Proceedings of ICML 2026
Abstract

Large language models exhibit remark-
able zero-shot capabilities across diverse benchmarks.

1 Introduction

Empirical evaluations frequently suffer from method-
ological confounding when training corpora overlap.
- 1 -
''',
      '''
Proceedings of ICML 2026
2.1 Experimental Setup

We evaluate three state-of-the-art architectures across ten
independent random seeds to ensure statistical reliability.
- 2 -
''',
      '''
Proceedings of ICML 2026
References

Smith et al. (2025) Foundations of Representation Learning.
- 3 -
''',
    ];

    final doc = PdfReflowEngine.reflowPages(
      rawPages: pages,
      fallbackTitle: 'ICML Paper',
    );

    final allText =
        doc.chapters.expand((c) => c.paragraphs).join('\n');
    expect(allText.contains('Proceedings of ICML 2026'), isFalse);
    expect(allText.contains('- 1 -'), isFalse);
    expect(allText.contains('remarkable zero-shot capabilities'), isTrue);
    expect(allText.contains('methodological confounding'), isTrue);
    expect(allText.contains('state-of-the-art'), isTrue);
    expect(
      doc.chapters.map((c) => c.title),
      containsAll(<String>['Abstract', '1 Introduction', '2.1 Experimental Setup', 'References']),
    );
  });

  test('T4.2 ScanImportService imports 5 pages offline, reports progress, appends pages, and cancels cleanly', () async {
    final db = AppDatabase.inMemory();
    final tempDir = await Directory.systemTemp.createTemp('lingfer_scan_test_');
    addTearDown(() async {
      await db.close();
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    final importService = ImportService(
      booksDao: db.booksDao,
      storageDirProvider: () async => tempDir,
    );
    final offlineAi = AiClient(vocabDao: db.vocabDao, proxyUrl: '', appSecret: '');
    final scanService = ScanImportService(
      importService: importService,
      booksDao: db.booksDao,
      readerDao: db.readerDao,
      aiClient: offlineAi,
      ocrExtractor: (imgPath) async =>
          'Scanned textbook paragraph from $imgPath with ubiquitous terms.',
    );

    final progressEvents = <String>[];
    final fiveImages = List<String>.generate(5, (i) => '/tmp/scan_$i.jpg');
    final bookId = await scanService.importImagesAsBook(
      imagePaths: fiveImages,
      title: 'Linear Algebra Notes',
      onProgress: (done, total) => progressEvents.add('$done/$total'),
    );

    expect(bookId, isNotNull);
    expect(progressEvents, <String>['1/5', '2/5', '3/5', '4/5', '5/5']);
    expect(await db.readerDao.getChaptersForBook(bookId!), hasLength(5));

    // Append 2 additional scanned pages
    final appended = await scanService.appendImagesToScanBook(
      bookId: bookId,
      imagePaths: const <String>['/tmp/scan_5.jpg', '/tmp/scan_6.jpg'],
    );
    expect(appended, isTrue);
    expect(await db.readerDao.getChaptersForBook(bookId), hasLength(7));

    // Cancellation stops import immediately
    final token = ScanCancelToken()..cancel();
    final cancelledId = await scanService.importImagesAsBook(
      imagePaths: fiveImages,
      title: 'Cancelled Scan',
      cancelToken: token,
    );
    expect(cancelledId, isNull);
  });

  test(
    'B1 checks all installed editions through Drift, matching section counts and both endpoints',
    () async {
      expect(File('assets/books/SOURCES.md').existsSync(), isTrue);

      final db = AppDatabase.inMemory();
      final tempDir = await Directory.systemTemp.createTemp(
        'lingfer_booklist_',
      );
      addTearDown(() async {
        await db.close();
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });

      final importService = ImportService(
        booksDao: db.booksDao,
        storageDirProvider: () async =>
            Directory(p.join(tempDir.path, 'books')),
      );
      final offlineRepo = BooklistRepository(
        importService: importService,
        httpClient: MockClient(
          (_) async => throw const SocketException('Offline in test'),
        ),
      );

      final catalog = await offlineRepo.loadCatalog();
      expect(catalog, hasLength(13));
      expect(catalog.map((b) => b.tier).toSet(), {'cet4', 'cet6', 'ky_ielts'});
      expect(catalog.where((b) => b.chapterCount == 1), hasLength(3));
      expect(catalog.every((b) => b.isBundled), isTrue);
      final remoteItem = catalog.last.asDownload(
        Uri.parse('https://example.invalid/remote.epub'),
      );
      await expectLater(
        () => offlineRepo.addCatalogBookToLibrary(remoteItem),
        throwsA(
          isA<LingferError>().having(
            (e) => e.userMessage,
            'userMessage',
            '需要联网下载',
          ),
        ),
      );
      final rows =
          (jsonDecode(await rootBundle.loadString('assets/books/booklist.json'))
                  as List)
              .cast<Map<String, dynamic>>();
      String digest(String text) =>
          sha256.convert(utf8.encode(text)).toString();
      for (final item in catalog) {
        final row = rows.singleWhere((r) => r['id'] == item.id);
        final bookId = await offlineRepo.addCatalogBookToLibrary(item);
        final book = (await db.booksDao.getBookById(bookId))!;
        expect(book.contentHash, item.digest);
        final sections = await db.readerDao.getChaptersForBook(bookId);
        expect(sections, hasLength(item.chapterCount), reason: item.id);
        final first = await db.readerDao.getParagraphsForChapter(
          sections.first.id,
        );
        final last = await db.readerDao.getParagraphsForChapter(
          sections.last.id,
        );
        expect(first.first.content, sections.first.title, reason: item.id);
        expect(
          digest(first[1].content),
          row['firstParagraphSha256'],
          reason: item.id,
        );
        expect(
          digest(last.last.content),
          row['lastParagraphSha256'],
          reason: item.id,
        );
        expect(await offlineRepo.addCatalogBookToLibrary(item), bookId);
      }
      expect(await db.booksDao.getAllBooks(), hasLength(catalog.length));
      offlineRepo.dispose();
    },
  );

  test('Phase F: PdfPageLayoutData hit-tests word boxes and extracts de-hyphenated sentences', () {
    final layout = PdfXyCutAnalyzer.analyze(
      pageIndex: 0,
      orderedPageText:
          'We propose the Transformer architecture, dispens-\ning with recurrence and convolutions entirely.',
      rawWords: const <RawPdfWord>[
        RawPdfWord(
          surface: 'Transformer',
          x: 0.20,
          y: 0.10,
          w: 0.14,
          h: 0.02,
          clearanceAbove: 0.03,
        ),
        RawPdfWord(
          surface: 'dispensing',
          x: 0.55,
          y: 0.10,
          w: 0.12,
          h: 0.02,
          clearanceAbove: 0.005,
        ),
      ],
    );

    const canvasSize = Size(400, 600);
    final hit = layout.hitTestWordIndex(const Offset(240, 65), canvasSize);
    expect(hit, 1);
    expect(
      layout.extractSentenceForWord(0),
      contains('Transformer architecture'),
    );
    expect(layout.hitTestWordIndex(const Offset(20, 400), canvasSize), isNull);
  });

  test('Stage G0: Recursive XY-Cut orders two-column pages, isolates captions, and disambiguates duplicate words', () {
    final rawJson = jsonDecode(
      File('test/fixtures/two_column_page.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final rawWords = (rawJson['words'] as List<dynamic>).map((item) {
      final m = item as Map<String, dynamic>;
      return RawPdfWord(
        surface: m['surface'] as String,
        x: (m['x'] as num).toDouble(),
        y: (m['y'] as num).toDouble(),
        w: (m['w'] as num).toDouble(),
        h: (m['h'] as num).toDouble(),
        trailingPunct: (m['trailingPunct'] as String?) ?? '',
      );
    }).toList();

    final layout = PdfXyCutAnalyzer.analyze(pageIndex: 0, rawWords: rawWords);
    final surfaces = layout.words.map((w) => w.surface).toList();

    // 1. Left column completely precedes Right column, and Figure 1 caption comes after body columns
    final leftStart = surfaces.indexOf('Left');
    final leftSecondPara = surfaces.indexOf('Second');
    final rightStart = surfaces.indexOf('Right');
    final captionStart = surfaces.indexOf('Figure');
    expect(leftStart, greaterThan(0));
    expect(leftSecondPara, greaterThan(leftStart));
    expect(rightStart, greaterThan(leftSecondPara));
    expect(captionStart, greaterThan(rightStart));

    // 2. Duplicate word 'discrepancy' appears twice and extracts its own column's sentence
    final discIndices = <int>[];
    for (var i = 0; i < layout.words.length; i++) {
      if (layout.words[i].surface == 'discrepancy') discIndices.add(i);
    }
    expect(discIndices, hasLength(2));
    final sentLeft = layout.extractSentenceForWord(discIndices[0]);
    final sentRight = layout.extractSentenceForWord(discIndices[1]);
    expect(sentLeft, contains('Left encoder layers reduce variance'));
    expect(sentLeft, isNot(contains('beam search')));
    expect(sentRight, contains('Right decoder heads amplify latency'));
    expect(sentRight, contains('beam search.'));
    expect(sentRight, isNot(contains('batches')));

    // 3. Paragraph extraction neither crosses columns nor absorbs the spanning Figure caption or second left paragraph
    final leftPara1 = layout.extractParagraphForWord(leftStart);
    expect(leftPara1.text, contains('Left encoder layers'));
    expect(leftPara1.text, isNot(contains('Second left paragraph')));
    expect(leftPara1.text, isNot(contains('Right decoder')));
    expect(leftPara1.text, isNot(contains('Figure 1')));
  });

  test('Stage G2: PdfCropOcrHelper auto-OCR gate, column clamping, and Law 1 pure-marks enforcement', () {
    expect(PdfCropOcrHelper.needsAutoOcrFallback(''), isTrue);
    expect(PdfCropOcrHelper.needsAutoOcrFallback('12.4 % = 0.03'), isTrue);
    expect(PdfCropOcrHelper.needsAutoOcrFallback('only two'), isTrue);
    expect(
      PdfCropOcrHelper.needsAutoOcrFallback('three valid words'),
      isFalse,
    );

    final rawJson = jsonDecode(
      File('test/fixtures/two_column_page.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final rawWords = (rawJson['words'] as List<dynamic>).map((item) {
      final m = item as Map<String, dynamic>;
      return RawPdfWord(
        surface: m['surface'] as String,
        x: (m['x'] as num).toDouble(),
        y: (m['y'] as num).toDouble(),
        w: (m['w'] as num).toDouble(),
        h: (m['h'] as num).toDouble(),
      );
    }).toList();
    final layout = PdfXyCutAnalyzer.analyze(pageIndex: 0, rawWords: rawWords);
    final leftIdx = layout.words.indexWhere((w) => w.surface == 'Left');
    final leftCol = layout.words[leftIdx].columnIndex;
    final lastLeftIdx =
        layout.words.lastIndexWhere((w) => w.columnIndex == leftCol);
    final rightIdx = layout.words.indexWhere((w) => w.surface == 'Right');

    // P0-2 (R3): Single source of truth for startKnob & endKnob geometry
    const wordPx = Rect.fromLTWH(40, 100, 60, 16);
    expect(PdfHandleGeometry.startKnob(wordPx), const Offset(40, 94.5));
    expect(PdfHandleGeometry.endKnob(wordPx), const Offset(100, 121.5));
    expect(PdfHandleGeometry.hitRadius, greaterThanOrEqualTo(36.0));

    // V2.6.1: Dragging down to y=560 crosses past leftCol (y=0.28) into the lower Figure 1 caption (y=0.75),
    // and dragging horizontally over to the right column freely crosses into right column!
    final pastBottomLeft = PdfCropOcrHelper.snapHandleToWord(
      localPos: const Offset(170, 560),
      pageSize: const Size(400, 600),
      layout: layout,
      isStartHandle: false,
    );
    expect(pastBottomLeft, isNotNull);
    expect(pastBottomLeft, greaterThan(lastLeftIdx));
    expect(layout.words[pastBottomLeft!].surface, 'architecture');

    final crossedToRight = PdfCropOcrHelper.snapHandleToWord(
      localPos: Offset(
        layout.words[rightIdx].x * 400 + 8,
        layout.words[rightIdx].y * 600 + 18,
      ),
      pageSize: const Size(400, 600),
      layout: layout,
      isStartHandle: false,
    );
    expect(crossedToRight, rightIdx);

    // Law 1 & Law 2: PdfPureMarksPainter never invokes TextPainter to draw inline Chinese on PDF bitmaps
    final painterSource = File(
      'lib/features/reader/ui/pdf_pure_marks_painter.dart',
    ).readAsStringSync();
    expect(painterSource.contains('TextPainter('), isFalse);

    // CupertinoActionSheet is eliminated from reader_sheets.dart
    final sheetsSource = File(
      'lib/features/reader/ui/reader_sheets.dart',
    ).readAsStringSync();
    expect(sheetsSource.contains('CupertinoActionSheet'), isFalse);
  });
}
