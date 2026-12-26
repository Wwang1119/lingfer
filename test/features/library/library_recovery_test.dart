import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/features/importer/data/scan_import_service.dart';
import 'package:lingfer/features/importer/data/v1_migration_service.dart';
import 'package:lingfer/features/library/data/booklist_repository.dart';
import 'package:lingfer/features/library/ui/bookshelf_add_button.dart';
import 'package:lingfer/features/library/ui/bookshelf_sheets.dart';
import 'package:lingfer/features/library/ui/legacy_recovery_sheet.dart';
import 'package:lingfer/features/library/ui/library_pickers.dart';
import 'package:lingfer/features/library/ui/library_screen.dart';
import 'package:lingfer/features/library/ui/populated_bookshelf_view.dart';

import '../../app/shell_fixture.dart';

class _Picker implements LibraryFilePicker, LibraryImagePicker {
  final file = Completer<String?>();
  int calls = 0;
  @override
  Future<String?> pickVerifiedBookFile() {
    calls++;
    return file.future;
  }

  @override
  Future<String?> captureFromCamera() async => 'photo';
  @override
  Future<List<String>> pickMultipleFromPhotos() async => [];
}

class _Scan extends Fake implements ScanImportService {
  final done = Completer<String?>();
  ScanCancelToken? token;
  @override
  Future<String?> importImagesAsBook({
    required List<String> imagePaths,
    required String title,
    void Function(int, int)? onProgress,
    ScanCancelToken? cancelToken,
    ConfirmPartialScan? confirmPartial,
  }) {
    token = cancelToken;
    return done.future;
  }
}

Future<AppDatabase> _database({bool empty = false}) async {
  final db = AppDatabase.inMemory();
  addTearDown(db.close);
  if (!empty) await populateShell(db);
  return db;
}

Future<void> _mount(
  WidgetTester tester,
  AppDatabase db, {
  Future<V1MigrationReport> Function()? migrate,
  Stream<List<Book>> Function()? books,
  _Picker? picker,
  _Scan? scan,
  Widget? page,
  bool wide = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = wide ? const Size(740, 320) : const Size(320, 640);
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(() {
    tester.view.reset();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        booklistCatalogProvider.overrideWith(
          (_) async => const <BooklistItem>[],
        ),
        v1MigrationReportProvider.overrideWith(
          (_) async => migrate == null ? const V1MigrationReport() : migrate(),
        ),
        if (books != null) booksStreamProvider.overrideWith((_) => books()),
        if (picker != null) ...[
          libraryFilePickerProvider.overrideWithValue(picker),
          libraryImagePickerProvider.overrideWithValue(picker),
        ],
        if (scan != null) scanImportServiceProvider.overrideWithValue(scan),
      ],
      child: MaterialApp(
        theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.sepia),
        home: page ?? const LibraryScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

Future<void> _show(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(
    target,
    110,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
  expect(target.hitTestable(), findsOneWidget);
  expect(tester.takeException(), isNull);
}

const _partial = V1MigrationReport(
  newlyMigratedBooks: 4,
  isComplete: false,
  retryableFailures: [
    V1RetryableFailure(
      key: 'unavailable',
      displayName: '旧书名很长时应当允许用户向下滚动查看内容和操作按钮',
      reason: 'path must not be displayed',
    ),
    V1RetryableFailure(key: 'err', displayName: 'second', reason: 'test'),
  ],
  unsupportedPreserved: [
    V1UnsupportedPreservedFile(
      fileName: '旧文档与生词记录.docx',
      preservedPath: 'private-directory/retained.docx',
      extension: 'docx',
    ),
  ],
);

void main() {
  testWidgets(
    'a failed shelf does not advertise an empty library and can retry',
    (tester) async {
      final db = (await tester.runAsync(_database))!;
      var calls = 0;
      await _mount(
        tester,
        db,
        books: () => ++calls == 1
            ? Stream<List<Book>>.error(StateError('private-cause'))
            : db.booksDao.watchAllBooks(),
      );
      expect(find.text(LingferShelfStrings.loadFailed), findsOneWidget);
      expect(find.text(LingferStrings.emptyLibraryTitle), findsNothing);
      expect(find.textContaining('private-cause'), findsNothing);
      await tester.tap(find.text(LingferShelfStrings.retryShelf));
      await tester.pumpAndSettle();
      expect(find.byType(PopulatedBookshelfView), findsOneWidget);
      expect(calls, 2);
    },
  );

  for (final wide in [true, false]) {
    testWidgets(
      'long restoration notices scroll with the shelf at 200%, wide=$wide',
      (tester) async {
        final db = (await tester.runAsync(() => _database(empty: !wide)))!;
        var attempts = 0;
        await _mount(
          tester,
          db,
          wide: wide,
          migrate: () async =>
              ++attempts == 1 ? _partial : const V1MigrationReport(),
        );
        final retry = find.byKey(const Key('v1_migration_retry_button'));
        await _show(tester, retry);
        await _show(
          tester,
          find.byKey(const Key('v1_migration_preserved_dismiss')),
        );
        expect(find.textContaining('private-directory'), findsNothing);
        final takeCopy = find.byKey(const Key('legacy_recovery_open'));
        await _show(tester, takeCopy);
        await tester.tap(takeCopy);
        await tester.pumpAndSettle();
        expect(find.byType(LegacyRecoverySheet), findsOneWidget);
        expect(find.textContaining('private-directory'), findsNothing);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(LegacyRecoverySheet), findsNothing);
        await _show(tester, find.text(LingferStrings.migratedBooksBanner(4)));
        if (!wide) {
          await _show(tester, find.text(LingferStrings.emptyLibraryTitle));
        }
        await tester.dragUntilVisible(
          retry,
          find.byType(Scrollable).first,
          const Offset(0, 140),
        );
        await tester.pumpAndSettle();
        await tester.tap(retry);
        await tester.pumpAndSettle();
        expect(attempts, 2);
        expect(retry, findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('read failure in the migration ledger has an independent retry', (
    tester,
  ) async {
    final db = (await tester.runAsync(() => _database(empty: true)))!;
    var attempts = 0;
    await _mount(
      tester,
      db,
      migrate: () async {
        if (++attempts == 1) throw StateError('no storage');
        return const V1MigrationReport();
      },
    );
    expect(find.text(LingferShelfStrings.restoreFailed), findsOneWidget);
    await tester.tap(find.text(LingferShelfStrings.retryRestore));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text(LingferShelfStrings.restoreFailed), findsNothing);
  });

  testWidgets(
    'picker blocks re-entry and leaving the shelf cancels a pending scan',
    (tester) async {
      final db = (await tester.runAsync(() => _database(empty: true)))!;
      final picker = _Picker();
      final scan = _Scan();
      await _mount(tester, db, picker: picker, scan: scan);
      void choose(String id) => tester
          .widget<TactileBookshelfAddButton>(
            find.byType(TactileBookshelfAddButton),
          )
          .onNativeActionSelected(id);
      choose('importFile');
      choose('importFile');
      await tester.pump();
      expect(picker.calls, 1);
      picker.file.completeError(StateError('private-cause'));
      await tester.pumpAndSettle();
      expect(find.text(LingferShelfStrings.filePickerFailed), findsOneWidget);
      choose('cameraOcr');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(scan.token?.isCancelled, isFalse);
      expect(find.text(LingferShelfStrings.scan(0, 1)), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(scan.token?.isCancelled, isTrue);
      scan.done.complete(null);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'metadata writes cannot undo a second editor or recreate a removed book',
    () async {
      final db = await _database();
      final book = (await db.booksDao.getAllBooks()).first;
      Future<void> save(String title) => db.booksDao.updateBookMetadata(
        bookId: book.id,
        title: title,
        author: '',
        expected: book,
      );
      await save('  新书名  ');
      await expectLater(save('旧编辑页'), throwsStateError);
      final current = await db.booksDao.getBookById(book.id);
      expect(current?.title, '新书名');
      expect(current?.author, '');
      await db.booksDao.deleteBookCascade(book.id);
      await expectLater(save('已移除'), throwsStateError);
    },
  );

  testWidgets('rename keeps draft and retry above a landscape keyboard', (
    tester,
  ) async {
    final db = (await tester.runAsync(_database))!;
    final book = (await tester.runAsync(db.booksDao.getAllBooks))!.first;
    var calls = 0;
    await _mount(
      tester,
      db,
      wide: true,
      page: Scaffold(
        body: RenameBookSheet(
          book: book,
          onSave: (title, author) async {
            calls++;
            if (calls == 1) throw StateError('failed');
          },
        ),
      ),
    );
    final field = find.byType(CupertinoTextField).first;
    await tester.enterText(field, '草稿');
    tester.view.viewInsets = const FakeViewPadding(bottom: 190);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final save = find.text(LingferStrings.saveChanges);
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text(LingferShelfStrings.renameFailed), findsOneWidget);
    expect(tester.widget<CupertinoTextField>(field).controller!.text, '草稿');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(calls, 2);
  });
}
