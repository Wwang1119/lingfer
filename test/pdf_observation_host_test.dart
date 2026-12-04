import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/pdf_probe/pdf_observation_chrome.dart';
import 'package:lingfer/pdf_probe/pdf_observation_host.dart';
import 'package:lingfer/pdf_probe/pdf_probe_models.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('reading status', () {
    test('keeps honest status and never claims the sentence was restored', () {
      final status = composePdfReadingStatus(
        decision: const LocateRejected(LocateFailure.pageIdentityUnproven),
        verdict: RestoreVerdict.unverified,
        note: '已经翻页，旧偏移不能当作回位通过',
      );
      expect(status, isNotNull);
      expect(status!.primary, '回位未验证');
      expect(status.secondary, '未能确认选区所在页');
      expect(status.primary.contains('原句已恢复'), isFalse);
      expect(status.secondary!.contains('原句已恢复'), isFalse);

      for (final verdict in RestoreVerdict.values) {
        for (final failure in LocateFailure.values) {
          final next = composePdfReadingStatus(
            decision: LocateRejected(failure),
            verdict: verdict,
            note: '回到前台，读回未验证，不是原句已恢复',
          );
          expect(next?.primary.contains('原句已恢复') ?? false, isFalse);
          expect(next?.secondary?.contains('原句已恢复') ?? false, isFalse);
        }
      }
    });

    test('leaves the page clear when there is only lab copy', () {
      expect(
        composePdfReadingStatus(
          decision: null,
          verdict: RestoreVerdict.selectionRestored,
          note: '重开读回 zoom 1.0 x 0.0 y 0.0，原句已恢复',
        ),
        isNull,
      );
      expect(
        composePdfReadingStatus(
          decision: null,
          verdict: null,
          note: '已按离开时视野记录，未当作回位通过',
        ),
        isNull,
      );
      expect(labNote('回到前台，读回未验证，不是原句已恢复'), isNull);
      expect(displayVerdictLabel(RestoreVerdict.selectionRestored), isNull);
      expect(displayVerdictLabel(RestoreVerdict.unverified), '回位未验证');
    });

    test('docks the card off a sentence that sits in the lower page', () {
      const viewport = Size(390, 844);
      const low = Rect.fromLTWH(24, 700, 300, 40);
      const high = Rect.fromLTWH(24, 120, 300, 36);
      expect(
        dockStatusCardOnTop(selection: low, viewport: viewport, lineCount: 1),
        isTrue,
      );
      expect(
        dockStatusCardOnTop(selection: high, viewport: viewport, lineCount: 1),
        isFalse,
      );
      expect(
        dockStatusCardOnTop(selection: null, viewport: viewport, lineCount: 1),
        isFalse,
      );
      expect(
        selectionInPageSpace(
          globalSelection: const Rect.fromLTWH(30, 140, 80, 20),
          pageOrigin: const Offset(0, 47),
        ),
        const Rect.fromLTWH(30, 93, 80, 20),
      );
    });
  });

  test('a word inside a line becomes that sentence', () {
    const lines = <ProbeGlyphLine>[
      ProbeGlyphLine(
        pageIndex: 0,
        text: 'Synthetic probe page one.',
        bounds: Rect.fromLTRB(72, 60, 258.8, 76),
      ),
      ProbeGlyphLine(
        pageIndex: 0,
        text: 'This file was written for the offline probe.',
        bounds: Rect.fromLTRB(72, 88, 358.3, 104),
      ),
      ProbeGlyphLine(
        pageIndex: 1,
        text: 'Synthetic probe page two.',
        bounds: Rect.fromLTRB(72, 60, 257, 76),
      ),
    ];
    expect(
      sentenceForSelection(selectedText: 'Synthetic', lines: lines)?.text,
      'Synthetic probe page one.',
    );
    expect(
      sentenceForSelection(
        selectedText: 'Synthetic',
        lines: lines,
        preferredPageIndex: 1,
      )?.text,
      'Synthetic probe page two.',
    );
    final wrapped = sentenceForSelection(
      selectedText: 'implicit',
      lines: const [
        ProbeGlyphLine(
          pageIndex: 0,
          text: 'These results suggest that implicit',
          bounds: Rect.fromLTWH(10, 20, 180, 16),
        ),
        ProbeGlyphLine(
          pageIndex: 0,
          text: 'statistical learning continues.',
          bounds: Rect.fromLTWH(10, 48, 160, 16),
        ),
      ],
    );
    expect(wrapped?.lines, hasLength(2));
    expect(
      wrapped?.text,
      'These results suggest that implicit statistical learning continues.',
    );
  });

  test('sentence handles stay inside the line instead of the next one', () {
    const line = Rect.fromLTWH(40, 80, 220, 16);
    final chrome = selectionChromeFor(lineRects: const [line]);
    expect(chrome, isNotNull);
    expect(chrome!.washes.single, line);
    expect(chrome.startHandle.top, greaterThanOrEqualTo(line.top));
    expect(chrome.startHandle.bottom, lessThanOrEqualTo(line.bottom));
    expect(chrome.endHandle.top, greaterThanOrEqualTo(line.top));
    expect(chrome.endHandle.bottom, lessThanOrEqualTo(line.bottom));
    const nextLine = Rect.fromLTWH(40, 108, 220, 16);
    expect(chrome.startHandle.overlaps(nextLine), isFalse);
    expect(chrome.endHandle.overlaps(nextLine), isFalse);
  });

  testWidgets('painted handles stay on the sentence line', (tester) async {
    tester.view.physicalSize = const Size(400, 240);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    const line = Rect.fromLTWH(40, 80, 220, 16);
    final chrome = selectionChromeFor(lineRects: const [line])!;
    await tester.pumpWidget(PdfSentenceWash(chrome: chrome));
    final handle = tester.getRect(
      find.byKey(const Key('pdf-sentence-start-handle')),
    );
    const nextLine = Rect.fromLTWH(40, 108, 220, 16);
    expect(handle.overlaps(nextLine), isFalse);
    expect(tester.getRect(find.byKey(const Key('pdf-sentence-line-0'))), line);
  });

  test('pdf line bounds follow the viewer scroll', () {
    const bounds = Rect.fromLTWH(72, 60, 186.8, 16);
    const page = Size(612, 792);
    final local = viewerLocalRectForPdfBounds(
      pdfBounds: bounds,
      pageIndex: 0,
      pdfPageSize: page,
      viewportWidth: 390,
      zoom: 1,
      scrollX: 0,
      scrollY: 0,
    );
    const scale = 390 / 612;
    expect(local.left, closeTo(72 * scale, 0.01));
    expect(local.top, closeTo(60 * scale, 0.01));
    expect(local.height, closeTo(16 * scale, 0.01));
    final scrolled = viewerLocalRectForPdfBounds(
      pdfBounds: bounds,
      pageIndex: 0,
      pdfPageSize: page,
      viewportWidth: 390,
      zoom: 1,
      scrollX: 0,
      scrollY: 100,
    );
    expect(scrolled.top, closeTo(local.top - 100, 0.01));
  });

  testWidgets('the page fills the surface and the card misses the sentence', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);

    const low = Rect.fromLTWH(24, 700, 300, 40);
    await tester.pumpWidget(
      MaterialApp(
        theme: pdfObservationTheme(),
        home: Scaffold(
          body: PdfReadingSurface(
            page: const ColoredBox(color: Color(0xFFFFFFFF)),
            status: const PdfReadingStatus(primary: '未能确认选区所在页'),
            selectionInPage: low,
            onFinish: () {},
            onOpenRecord: () {},
          ),
        ),
      ),
    );

    final page = tester.getRect(find.byKey(const Key('pdf-observation-page')));
    final card = tester.getRect(find.byKey(const Key('pdf-observation-card')));
    final sentence = low.shift(page.topLeft);
    expect(page.height, greaterThan(800));
    expect(card.height, lessThan(140));
    expect(card.overlaps(sentence), isFalse);
    expect(card.bottom, lessThan(sentence.top));
    expect(find.text('未能确认选区所在页'), findsOneWidget);
    expect(find.text('完成'), findsOneWidget);
    expect(find.text('离线定位状态，不是生成解释'), findsNothing);
    expect(find.text('原句已恢复'), findsNothing);
    expect(find.textContaining('本地指纹'), findsNothing);
  });

  testWidgets('an upper sentence keeps the card at the bottom', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);

    const high = Rect.fromLTWH(24, 120, 300, 36);
    await tester.pumpWidget(
      MaterialApp(
        theme: pdfObservationTheme(),
        home: Scaffold(
          body: PdfReadingSurface(
            page: const ColoredBox(color: Color(0xFFFFFFFF)),
            status: const PdfReadingStatus(
              primary: '回位未验证',
              secondary: '未能确认选区所在页',
            ),
            selectionInPage: high,
            onFinish: () {},
            onOpenRecord: () {},
          ),
        ),
      ),
    );

    final page = tester.getRect(find.byKey(const Key('pdf-observation-page')));
    final card = tester.getRect(find.byKey(const Key('pdf-observation-card')));
    final sentence = high.shift(page.topLeft);
    expect(card.overlaps(sentence), isFalse);
    expect(card.top, greaterThan(sentence.bottom));
    expect(find.text('回位未验证'), findsOneWidget);
    expect(find.text('未能确认选区所在页'), findsOneWidget);
  });

  testWidgets('idle reading has no status card', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        theme: pdfObservationTheme(),
        home: const Scaffold(
          body: PdfReadingSurface(
            page: ColoredBox(color: Color(0xFFFFFFFF)),
            status: null,
            selectionInPage: null,
            onFinish: _noop,
            onOpenRecord: _noop,
          ),
        ),
      ),
    );

    expect(find.byKey(const Key('pdf-observation-card')), findsNothing);
    expect(find.byKey(const Key('pdf-observation-record')), findsOneWidget);
    expect(find.text('记录'), findsOneWidget);
    final page = tester.getSize(find.byKey(const Key('pdf-observation-page')));
    expect(page.height, greaterThan(800));
  });

  testWidgets('the record sheet holds lab copy and does not claim restore', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        theme: pdfObservationTheme(),
        home: const Scaffold(
          body: PdfObservationRecordSheet(
            fingerprint: '3d4d28ff32042782',
            controllerPageNumber: 1,
            decision: LocateRejected(LocateFailure.pageIdentityUnproven),
            verdict: RestoreVerdict.selectionRestored,
            note: '回到前台，读回未验证，不是原句已恢复',
            leave: PdfViewport(
              zoom: 1,
              scrollX: 0,
              scrollY: 0,
              width: 390,
              height: 844,
              orientation: PdfOrientation.portrait,
            ),
            onLeave: _noop,
            onReopen: _noop,
            onDismiss: _noop,
          ),
        ),
      ),
    );

    expect(find.text('离线定位状态，不是生成解释'), findsOneWidget);
    expect(find.text('本地指纹 3d4d28ff32042782'), findsOneWidget);
    expect(find.text('未能确认选区所在页'), findsOneWidget);
    expect(find.text('回位未验证'), findsNothing);
    expect(find.text('原句已恢复'), findsNothing);
    expect(find.textContaining('原句已恢复'), findsNothing);
    expect(find.byKey(const Key('pdf-observation-leave')), findsOneWidget);
    expect(find.byKey(const Key('pdf-observation-reopen')), findsOneWidget);
    expect(find.byKey(const Key('pdf-observation-dismiss')), findsOneWidget);
    final recordTop = tester.getTopLeft(find.text('观察记录')).dy;
    final leaveLine = tester.getBottomLeft(
      find.text('离开时 zoom 1.0 x 0.0 y 0.0'),
    );
    expect(leaveLine.dy - recordTop, lessThan(560));
  });

  testWidgets(
    'observation host keeps the PDF full and parks lab copy in the record',
    (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(const PdfObservationApp());
      await tester.pump();

      expect(find.byType(SfPdfViewer), findsOneWidget);
      expect(find.text('离线定位状态，不是生成解释'), findsNothing);
      expect(find.text('原句已恢复'), findsNothing);
      expect(find.textContaining('本地指纹'), findsNothing);
      expect(find.text('记录离开'), findsNothing);
      expect(find.byKey(const Key('pdf-observation-card')), findsNothing);
      final page = tester.getSize(
        find.byKey(const Key('pdf-observation-page')),
      );
      expect(page.height, greaterThan(700));

      await tester.tap(find.byKey(const Key('pdf-observation-record')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('离线定位状态，不是生成解释'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('离线定位状态，不是生成解释')).dy,
        greaterThan(180),
      );
      expect(find.byKey(const Key('pdf-observation-leave')), findsOneWidget);
      expect(find.byKey(const Key('pdf-observation-reopen')), findsOneWidget);
      expect(find.text('原句已恢复'), findsNothing);

      await tester.tap(find.byKey(const Key('pdf-observation-leave')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('离线定位状态，不是生成解释'), findsNothing);
      expect(find.text('原句已恢复'), findsNothing);

      await tester.tap(find.byKey(const Key('pdf-observation-record')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byKey(const Key('pdf-observation-reopen')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('回位未验证'), findsOneWidget);
      expect(find.text('原句已恢复'), findsNothing);
      expect(find.textContaining('zoom'), findsNothing);
      expect(find.textContaining('本地指纹'), findsNothing);

      await tester.tap(find.byKey(const Key('pdf-observation-finish')));
      await tester.pump();
      expect(find.text('回位未验证'), findsNothing);
      expect(find.byKey(const Key('pdf-observation-card')), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 600));
    },
  );
}

void _noop() {}
