import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';

import 'package:lingfer/features/companion/reading_assistant.dart';
import 'package:lingfer/models/book.dart';
import 'package:lingfer/models/vocabulary_level.dart';
import 'package:lingfer/screens/reading/pdf_reader_page.dart';
import 'package:lingfer/services/ai_consent_store.dart';
import 'package:lingfer/services/ai_translation_service.dart';
import 'package:lingfer/widgets/apple_glass_sheet.dart';

const _sample = Book(
  title: 'The Small Repair',
  author: '语渡样文',
  defaultLevel: VocabularyLevel.cet4,
  source: BookSource.asset,
  locator: 'assets/books/the_small_repair.pdf',
);

void main() {
  Future<void> prepare(
    WidgetTester tester,
    List<String> requests, {
    bool aiAllowed = true,
    Book book = _sample,
    List<List<String>>? pageRequests,
  }) async {
    tester.view.physicalSize = const Size(320, 560);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2.3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    SharedPreferences.setMockInitialValues({
      AiConsentStore.versionKey: AiConsentStore.currentVersion,
      AiConsentStore.allowedKey: aiAllowed,
    });
    const pdfChannel = MethodChannel('syncfusion_flutter_pdfviewer');
    final messenger = tester.binding.defaultBinaryMessenger;
    // Selection events are sent through the viewer's actual public callback.
    // Rasterization is supplied by the mobile plugin during device QA.
    messenger.setMockMethodCallHandler(pdfChannel, (call) async {
      return switch (call.method) {
        'initializePdfRenderer' || 'initializePdfRendererFromPath' => '2',
        'getPagesHeight' => [820.0, 820.0],
        'getPagesWidth' => [360.0, 360.0],
        _ => null,
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(pdfChannel, null));
    final ai = AiTranslationService(
      proxyUrl: 'https://public-fixture.invalid/proxy',
      appSecret: 'fixture-only',
      clientFactory: () => MockClient((request) async {
        final data = jsonDecode(request.body) as Map<String, dynamic>;
        final messages = data['messages'] as List;
        requests.add((messages.last as Map)['content'] as String);
        return http.Response(
          '{"choices":[{"message":{"content":"本地测试译文"}}]}',
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    final pageAssistant = ReadingAssistant(
      proxyUrl: 'https://public-fixture.invalid/proxy',
      appSecret: 'fixture-only',
      client: MockClient((request) async {
        final data = jsonDecode(request.body) as Map;
        final messages = data['messages'] as List;
        final prompt = (messages.first as Map)['content'] as String;
        expect(prompt, contains('原文语言：自动识别；目标语言：中文'));
        final userBody =
            jsonDecode((messages.last as Map)['content'] as String) as Map;
        final parts = (userBody['segments'] as List).cast<Map>();
        pageRequests?.add(parts.map((part) => part['text'] as String).toList());
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'content': jsonEncode({
                      'items': [
                        for (final part in parts)
                          {'segmentId': part['id'], 'translation': '本页测试译文'},
                      ],
                    }),
                  },
                },
              ],
            }),
          ),
          200,
        );
      }),
    );
    addTearDown(pageAssistant.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => PdfReaderPage(
                    book: book,
                    translationService: ai,
                    readingAssistant: pageAssistant,
                  ),
                ),
              ),
              child: const Text('打开样文'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开样文'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(SfPdfViewer), findsOneWidget);
    expect(
      tester.getTopLeft(find.byType(SfPdfViewer)).dy,
      greaterThanOrEqualTo(
        tester.getBottomLeft(find.byType(CupertinoNavigationBar)).dy,
      ),
    );
    final viewer = tester.widget<SfPdfViewer>(find.byType(SfPdfViewer));
    expect(viewer.enableTextSelection, isTrue);
    expect(viewer.canShowTextSelectionMenu, isFalse);
  }

  Future<void> select(WidgetTester tester, String? text) async {
    tester
        .widget<SfPdfViewer>(find.byType(SfPdfViewer))
        .onTextSelectionChanged!(
      PdfTextSelectionChangedDetails(
        text,
        text == null ? null : const Rect.fromLTWH(25, 58, 58, 18),
      ),
    );
    await tester.pump(const Duration(milliseconds: 1));
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<PdfDocument> useRealPage(
    WidgetTester tester,
    Book book,
    int page,
  ) async {
    final document = PdfDocument(
      inputBytes: File(book.locator).readAsBytesSync(),
    );
    addTearDown(document.dispose);
    final viewer = tester.widget<SfPdfViewer>(find.byType(SfPdfViewer));
    viewer.onDocumentLoaded!(PdfDocumentLoadedDetails(document));
    viewer.onPageChanged!(
      PdfPageChangedDetails(page, 1, page == 1, page == document.pages.count),
    );
    await tester.pump();
    return document;
  }

  testWidgets('Page comparison sends only the visible page of a real PDF', (
    tester,
  ) async {
    final pageRequests = <List<String>>[];
    await prepare(tester, [], pageRequests: pageRequests);
    final document = await useRealPage(tester, _sample, 2);
    final extractor = PdfTextExtractor(document);
    final first = extractor.extractTextLines(
      startPageIndex: 0,
      endPageIndex: 0,
    );
    final second = extractor.extractTextLines(
      startPageIndex: 1,
      endPageIndex: 1,
    );
    expect(pageRequests, isEmpty);
    expect(find.text('本页对照').hitTestable(), findsOneWidget);
    await tap(tester, find.text('本页对照'));
    expect(find.text('第 2 页'), findsOneWidget);
    expect(find.text('本页测试译文'), findsWidgets);
    final sent = pageRequests.expand((batch) => batch).toList();
    final joined = sent.join(' ');
    expect(sent.length, lessThan(second.length));
    expect(
      joined,
      contains(
        second.where((line) => line.text.trim().length > 20).first.text.trim(),
      ),
    );
    expect(
      joined,
      isNot(
        contains(
          first.where((line) => line.text.trim().length > 20).first.text.trim(),
        ),
      ),
    );
    await tap(tester, find.text('原版'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(SfPdfViewer), findsOneWidget);
    await AiConsentStore.setAllowed(false);
    await tap(tester, find.text('本页对照'));
    expect(find.text('第 2 页'), findsOneWidget);
    expect(find.text('本页测试译文'), findsWidgets);
    expect(pageRequests.expand((batch) => batch), sent);
  });

  testWidgets(
    'Page comparison shows PDF text offline and never uploads without consent',
    (tester) async {
      final pageRequests = <List<String>>[];
      await prepare(tester, [], aiAllowed: false, pageRequests: pageRequests);
      await useRealPage(tester, _sample, 1);
      await tap(tester, find.text('本页对照'));
      expect(find.text('联网 AI 设置'), findsOneWidget);
      expect(find.textContaining('联网 AI 尚未允许'), findsOneWidget);
      expect(
        find.widgetWithText(SelectableText, 'The Small Repair'),
        findsOneWidget,
      );
      expect(pageRequests, isEmpty);
    },
  );

  testWidgets('An image-only local PDF gives a scan hint without an upload', (
    tester,
  ) async {
    final temp = Directory.systemTemp.createTempSync('lingfer-image-page');
    addTearDown(() => temp.deleteSync(recursive: true));
    final source = PdfDocument();
    final photo = PdfBitmap(
      File('test/fixtures/reading-sample.png').readAsBytesSync(),
    );
    source.pages.add().graphics.drawImage(
      photo,
      const Rect.fromLTWH(0, 0, 100, 200),
    );
    final file = File('${temp.path}/scan.pdf')
      ..writeAsBytesSync(source.saveSync());
    source.dispose();
    final scannedBook = Book.fromLocalPath(
      file.path,
      defaultLevel: VocabularyLevel.cet4,
    );
    final pageRequests = <List<String>>[];
    await prepare(tester, [], book: scannedBook, pageRequests: pageRequests);
    await useRealPage(tester, scannedBook, 1);
    await tap(tester, find.text('本页对照'));
    expect(find.textContaining('本页没有可提取的文字'), findsOneWidget);
    expect(find.byType(SfPdfViewer), findsOneWidget);
    expect(pageRequests, isEmpty);
  });

  testWidgets('Dragging changes local copy without opening or calling AI', (
    tester,
  ) async {
    final requests = <String>[];
    await prepare(tester, requests);
    final copied = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    expect(find.text('复制'), findsNothing);
    expect(find.text('看中文'), findsNothing);
    await select(tester, 'umbrella');
    const range = '  my umbrella\r\nas I crossed the bridge.  ';
    await select(tester, range);
    expect(find.byType(AppleGlassPanel), findsNothing);
    expect(find.text('复制').hitTestable(), findsOneWidget);
    expect(find.text('看中文').hitTestable(), findsOneWidget);
    expect(find.byTooltip('清除选区').hitTestable(), findsOneWidget);
    expect(find.byTooltip('返回').hitTestable(), findsOneWidget);
    await tap(tester, find.text('复制'));
    expect(copied, [range]);
    expect(requests, isEmpty);
    expect(find.text('已复制'), findsOneWidget);
    expect(find.text('复制'), findsNothing);
    expect(find.text('The Small Repair'), findsOneWidget);

    await select(tester, 'umbrella');
    await select(tester, null);
    expect(find.text('看中文'), findsNothing);
    await select(tester, 'umbrella');
    await tap(tester, find.byTooltip('清除选区'));
    expect(find.text('复制'), findsNothing);
    await select(tester, 'umbrella');
    expect(find.text('复制'), findsOneWidget);
    await tap(tester, find.byTooltip('返回'));
    expect(find.text('打开样文'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Only explicit explanation hands the current selection to AI', (
    tester,
  ) async {
    final requests = <String>[];
    await prepare(tester, requests);
    await select(tester, 'first sentence');
    expect(requests, isEmpty);
    await tap(tester, find.text('看中文'));
    expect(find.text('整段翻译'), findsOneWidget);
    expect(find.text('核心生词'), findsOneWidget);
    expect(requests, ['first sentence']);

    await tap(tester, find.byIcon(CupertinoIcons.clear_thick));
    expect(find.byType(AppleGlassPanel), findsNothing);
    expect(find.text('复制'), findsOneWidget);
    await tap(tester, find.text('看中文'));
    expect(requests, ['first sentence', 'first sentence']);
    await select(tester, 'second sentence');
    expect(find.byType(AppleGlassPanel), findsNothing);
    expect(requests, ['first sentence', 'first sentence']);
    await tap(tester, find.text('看中文'));
    expect(requests, ['first sentence', 'first sentence', 'second sentence']);
    await select(tester, null);
    expect(find.byType(AppleGlassPanel), findsOneWidget);
    expect(
      tester
          .widget<AppleGlassPanel>(find.byType(AppleGlassPanel))
          .selectedTextListenable
          .value,
      'second sentence',
    );
    expect(requests, ['first sentence', 'first sentence', 'second sentence']);
    expect(find.text('看中文'), findsNothing);
    await tester.pump(const Duration(milliseconds: 250));
    expect(tester.takeException(), isNull);
  });

  testWidgets('The full explanation panel keeps the existing consent gate', (
    tester,
  ) async {
    final requests = <String>[];
    await prepare(tester, requests, aiAllowed: false);
    await select(tester, 'an offline selection');
    await tap(tester, find.text('看中文'));
    expect(find.byType(AppleGlassPanel), findsOneWidget);
    expect(requests, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('A delayed copy keeps a newly dragged selection active', (
    tester,
  ) async {
    final requests = <String>[];
    await prepare(tester, requests);
    final completion = Completer<void>();
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') await completion.future;
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await select(tester, 'first selection');
    await tester.tap(find.text('复制'));
    await select(tester, 'second selection');
    completion.complete();
    await tester.pump(const Duration(milliseconds: 550));
    expect(find.text('复制'), findsOneWidget);
    expect(find.byType(AppleGlassPanel), findsNothing);
    expect(requests, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
