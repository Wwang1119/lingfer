import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show ModalRoute;
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/lens_app.dart';
import 'package:lingfer/main.dart';
import 'package:lingfer/screens/reading/pdf_reader_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Cold and warm PDF opens retain both same-name books', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final root = Directory.systemTemp.createTempSync('lingfer_share_test_');
    addTearDown(() => root.deleteSync(recursive: true));
    final bytes = File('assets/books/the_small_repair.pdf').readAsBytesSync();
    final first = File('${root.path}/first/Reading.pdf')
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes);
    final second = File('${root.path}/second/Reading.pdf')
      ..createSync(recursive: true)
      ..writeAsBytesSync([...bytes, ...utf8.encode('\n% second file\n')]);

    const opens = MethodChannel('lingfer/file_open');
    const viewer = MethodChannel('syncfusion_flutter_pdfviewer');
    final messenger = tester.binding.defaultBinaryMessenger;
    final pending = <String>[first.path];
    final completed = <String>[];
    messenger.setMockMethodCallHandler(opens, (call) async {
      switch (call.method) {
        case 'pendingSharedPdfs':
          return pending.toList();
        case 'acknowledgeSharedPdf':
          final path = call.arguments as String;
          completed.add(path);
          pending.remove(path);
          return null;
      }
      fail('Unexpected PDF method: ${call.method}');
    });
    messenger.setMockMethodCallHandler(viewer, (call) async {
      return switch (call.method) {
        'initializePdfRenderer' || 'initializePdfRendererFromPath' => '2',
        'getPagesHeight' => [820.0, 820.0],
        'getPagesWidth' => [360.0, 360.0],
        _ => null,
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(opens, null));
    addTearDown(() => messenger.setMockMethodCallHandler(viewer, null));

    Future<void> settleReading() async {
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pump();
    }

    Future<void> warmOpen(String path) async {
      pending.add(path);
      await messenger.handlePlatformMessage(
        opens.name,
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('sharedPdfReady'),
        ),
        (_) {},
      );
      await settleReading();
    }

    PdfReaderPage reader() => tester.widget(
      find.byElementPredicate(
        (element) =>
            element.widget is PdfReaderPage &&
            ModalRoute.isCurrentOf(element) == true,
      ),
    );

    await tester.pumpWidget(const LingferRoot());
    await settleReading();
    expect(completed, [first.path]);
    expect(reader().book.title, 'Reading');
    expect(reader().book.locator, first.path);
    expect(find.textContaining('目标难度'), findsNothing);

    await warmOpen(second.path);
    expect(completed, [first.path, second.path]);
    expect(reader().book.title, 'Reading (2)');
    expect(reader().book.locator, second.path);

    await warmOpen(second.path);
    expect(completed, [first.path, second.path, second.path]);
    expect(reader().book.locator, second.path);
    lensNavigatorKey.currentState!.pop();
    await settleReading();
    expect(reader().book.locator, first.path);

    final preferences = await SharedPreferences.getInstance();
    final shelf = jsonDecode(preferences.getString('lens_shelf_v2')!) as List;
    expect(
      shelf.map((book) => book['locator']),
      unorderedEquals([first.path, second.path]),
    );
  }, variant: const TargetPlatformVariant({TargetPlatform.android}));
}
