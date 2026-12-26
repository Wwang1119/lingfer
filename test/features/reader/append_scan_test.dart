import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/features/importer/data/import_service.dart';
import 'package:lingfer/features/importer/data/scan_import_service.dart';
import 'package:lingfer/features/library/ui/library_pickers.dart';
import 'package:lingfer/features/reader/ui/reader_contents_sheet.dart';
import 'package:lingfer/features/reader/ui/reader_screen.dart';

import 'reader_widget_harness.dart' show seed, close;

class _Picker implements LibraryImagePicker {
  bool denied = false;
  int calls = 0;

  @override
  Future<String?> captureFromCamera() async => null;

  @override
  Future<List<String>> pickMultipleFromPhotos() async {
    calls++;
    if (denied) throw PlatformException(code: 'photo_access_denied');
    return ['first-photo', 'empty-photo'];
  }
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await Scrollable.ensureVisible(tester.element(target), alignment: .5);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

Future<AppDatabase> _mount(
  WidgetTester tester,
  _Picker picker, {
  OcrPageExtractor? extract,
  double scale = 1.0,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(326, 646);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  final db = AppDatabase.inMemory();
  final ai = AiClient(vocabDao: db.vocabDao, proxyUrl: '', appSecret: '');
  addTearDown(() async {
    tester.view.reset();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    ai.dispose();
    await db.close();
  });
  await seed(db, horizontal: false, format: 'scan');
  final scanner = ScanImportService(
    importService: ImportService(booksDao: db.booksDao),
    booksDao: db.booksDao,
    readerDao: db.readerDao,
    aiClient: ai,
    ocrExtractor:
        extract ??
        (path) async =>
            path == 'first-photo' ? 'A new scanned paragraph. ' * 60 : '',
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        aiClientProvider.overrideWithValue(ai),
        libraryImagePickerProvider.overrideWithValue(picker),
        scanImportServiceProvider.overrideWithValue(scanner),
      ],
      child: MaterialApp(
        theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.light),
        home: const ReaderScreen(bookId: 'test'),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tapAt(const Offset(4, 305));
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  return db;
}

void main() {
  const platforms = TargetPlatformVariant({
    TargetPlatform.android,
    TargetPlatform.iOS,
  });
  final append = find.byKey(const Key('reader-append-scan'));
  final confirm = find.byKey(const Key('p1_photo_preview_confirm'));
  testWidgets(
    'append, approve missing page, reload contents and jump while keeping a return point',
    (tester) async {
      final picker = _Picker();
      final db = await _mount(tester, picker);
      await _tap(tester, append);
      expect(find.text(LingferShelfStrings.appendPreview(2)), findsOneWidget);
      await _tap(tester, confirm);
      expect(find.text(LingferShelfStrings.partialTitle), findsOneWidget);
      expect(await db.readerDao.getChaptersForBook('test'), hasLength(4));
      await _tap(tester, find.text(LingferShelfStrings.continueScan));
      expect(picker.calls, 1);
      expect(await db.readerDao.getChaptersForBook('test'), hasLength(5));
      await _tap(tester, find.text(LingferShelfStrings.appendView));
      await tester.tapAt(const Offset(4, 305));
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(const Key('reader_toolbar_toc_button')));
      final toc = tester.widget<ReaderContentsSheet>(
        find.byType(ReaderContentsSheet),
      );
      expect(toc.location.paragraph.content, startsWith('A new scanned'));
      expect(toc.window.chapters, hasLength(5));
      expect(toc.onReturn, isNotNull);
      await close(tester);
    },
    variant: platforms,
  );

  testWidgets(
    'cancelling an active import leaves the reader and original pages intact',
    (tester) async {
      final gate = Completer<String>();
      final db = await _mount(
        tester,
        _Picker(),
        scale: 1.8,
        extract: (_) => gate.future,
      );
      await _tap(tester, append);
      await _tap(tester, confirm);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      await _tap(tester, find.text(LingferStrings.cancel));
      gate.complete('Late OCR result');
      await tester.pumpAndSettle();
      expect(await db.readerDao.getChaptersForBook('test'), hasLength(4));
      expect(find.byType(ReaderScreen), findsOneWidget);
      expect(find.text(LingferShelfStrings.appendView), findsNothing);
      await close(tester);
    },
    variant: platforms,
  );

  testWidgets('permission denial enables a new attempt in the same toolbar', (
    tester,
  ) async {
    final picker = _Picker()..denied = true;
    await _mount(tester, picker);
    await _tap(tester, append);
    expect(find.text(LingferShelfStrings.galleryDenied), findsOneWidget);
    picker.denied = false;
    await _tap(tester, append);
    expect(confirm, findsOneWidget);
    expect(picker.calls, 2);
    await close(tester);
  });
}
