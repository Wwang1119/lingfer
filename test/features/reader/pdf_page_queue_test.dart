import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/features/importer/data/pdf_importer.dart';
import 'package:lingfer/features/importer/domain/pdf_page_layout.dart';
import 'package:lingfer/features/reader/domain/pdf_page_gloss_controller.dart';
import 'package:lingfer/features/reader/domain/pdf_page_queue.dart';

class _DelayedPages extends PdfImporter {
  final started = <String>[];
  final blocked = Completer<void>();
  int active = 0, peak = 0;

  @override
  Future<List<PdfPageDimension>> getDocumentPageSizes(String path) async =>
      List.filled(1600, const PdfPageDimension(width: 600, height: 800));

  Future<void> _hold(String label) async {
    started.add(label);
    active++;
    if (active > peak) peak = active;
    await blocked.future;
    active--;
  }

  @override
  Future<Uint8List?> renderPagePng({
    required String path,
    required int pageIndex,
    double width = 1080,
  }) async {
    await _hold('raster-$pageIndex');
    return Uint8List(8);
  }

  @override
  Future<PdfPageLayoutData> extractPageLayout({
    required String path,
    required int pageIndex,
    String languageCode = 'en',
  }) async {
    await _hold('text-$pageIndex-$languageCode');
    return PdfPageLayoutData(
      pageIndex: pageIndex,
      pageText: 'river',
      words: const [
        PdfWordBox(
          surface: 'river',
          x: .1,
          y: .1,
          w: .1,
          h: .02,
          clearanceAbove: .02,
        ),
      ],
    );
  }
}

void main() {
  late _DelayedPages pages;
  late PdfPageGlossController reader;
  int updates = 0;
  setUp(() async {
    updates = 0;
    pages = _DelayedPages();
    reader = PdfPageGlossController(
      pdfPath: 'lecture.pdf',
      pdfImporter: pages,
      fallbackParagraphs: const [],
      loadParagraphs: (_) async => throw StateError('missing index'),
    );
    await reader.initDocumentSizes();
  });
  tearDown(() {
    reader.dispose();
    if (!pages.blocked.isCompleted) pages.blocked.complete();
  });

  Future<void> render(int i) =>
      reader.ensurePageLoaded(i, onUpdated: () => updates++);

  test(
    '1,500 skipped pages never enter the two native workers, final page takes priority',
    () async {
      for (var i = 0; i <= 1500; i++) {
        reader.setDisplayRange(i, i);
        await render(i);
        await render(i + 1);
        await render(i);
      }
      expect(pages.started, ['raster-0', 'text-0-en']);
      pages.blocked.complete();
      await Future<void>.delayed(Duration.zero);
      expect(pages.peak, PdfPageQueue.concurrency);
      expect(pages.started.take(4), [
        'raster-0',
        'text-0-en',
        'raster-1500',
        'text-1500-en',
      ]);
      expect(pages.started, hasLength(8));
      expect(reader.cachedPagePng(0), isNull);
      expect(reader.cachedPageLayout(0), isNull);
      expect(reader.cachedPagePng(1500), isNotNull);
      expect(reader.cachedPageLayout(1500)!.words.single.surface, 'river');
      expect(updates, 6);
    },
  );

  test(
    'a language change discards queued text but preserves scarce raster jobs',
    () async {
      reader.setDisplayRange(1, 2);
      await render(1);
      await render(2);
      reader.updateLanguageCode('fr');
      await render(1);
      await render(2);
      pages.blocked.complete();
      await Future<void>.delayed(Duration.zero);
      expect(
        pages.started,
        unorderedEquals([
          'raster-1',
          'text-1-en',
          'raster-2',
          'text-1-fr',
          'text-2-fr',
        ]),
      );
      expect(updates, 4);
      expect(pages.peak, 2);
    },
  );

  test(
    'closing the book drops queued work and ignores both running completions',
    () async {
      reader.setDisplayRange(0, 8);
      for (var i = 0; i < 9; i++) {
        await render(i);
      }
      reader.dispose();
      pages.blocked.complete();
      await Future<void>.delayed(Duration.zero);
      expect(pages.started, hasLength(2));
      expect(pages.active, 0);
      expect(updates, 0);
      expect(reader.cachedPagePng(0), isNull);
    },
  );
}
