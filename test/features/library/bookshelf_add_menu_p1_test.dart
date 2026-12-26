import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:lingfer/app/app.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/features/importer/data/import_service.dart';
import 'package:lingfer/features/importer/data/scan_import_service.dart';
import 'package:lingfer/features/importer/data/v1_migration_service.dart';
import 'package:lingfer/features/library/data/booklist_repository.dart';
import 'package:lingfer/features/library/ui/add_content_sheet.dart';
import 'package:lingfer/features/library/ui/booklist_sheet.dart';
import 'package:lingfer/features/library/ui/library_pickers.dart';
import 'package:lingfer/features/library/ui/library_screen.dart';
import 'package:lingfer/features/library/ui/photo_selection_preview_sheet.dart';
import 'package:lingfer/features/settings/data/reading_prefs.dart';
import 'package:lingfer/features/settings/ui/settings_language_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeFilePicker implements LibraryFilePicker {
  int calls = 0;
  String? nextPath;
  PlatformException? errorToThrow;

  @override
  Future<String?> pickVerifiedBookFile() async {
    calls += 1;
    if (errorToThrow != null) throw errorToThrow!;
    return nextPath;
  }
}

class _FakeImagePicker implements LibraryImagePicker {
  int cameraCalls = 0;
  int photoCalls = 0;
  String? nextCameraPath;
  List<String> nextPhotoPaths = const <String>[];
  PlatformException? cameraError;
  PlatformException? photoError;

  @override
  Future<String?> captureFromCamera() async {
    cameraCalls += 1;
    if (cameraError != null) throw cameraError!;
    return nextCameraPath;
  }

  @override
  Future<List<String>> pickMultipleFromPhotos() async {
    photoCalls += 1;
    if (photoError != null) throw photoError!;
    return nextPhotoPaths;
  }
}

class _SpyScanImportService extends ScanImportService {
  _SpyScanImportService({required AppDatabase db})
      : super(
          importService: ImportService(booksDao: db.booksDao),
          booksDao: db.booksDao,
          readerDao: db.readerDao,
          aiClient: AiClient(vocabDao: db.vocabDao),
          ocrExtractor: (_) async => 'Sample recognized paragraph.',
        );

  final List<List<String>> importedBatches = <List<String>>[];

  @override
  Future<String?> importImagesAsBook({
    required List<String> imagePaths,
    required String title,
    void Function(int completed, int total)? onProgress,
    ScanCancelToken? cancelToken,
    ConfirmPartialScan? confirmPartial,
  }) async {
    importedBatches.add(List<String>.of(imagePaths));
    return null;
  }
}

const List<BooklistItem> _kTestCatalog = <BooklistItem>[
  BooklistItem(
    id: 'gift_magi',
    title: 'The Gift of the Magi',
    author: 'O. Henry',
    tier: 'cet4',
    glossPer1k: 18.0,
    summaryZh: '欧·亨利经典短篇',
    sourceUrl: 'https://gutenberg.example/1',
    bundledAsset: 'assets/books/the_gift_of_the_magi.epub',
  ),
  BooklistItem(
    id: 'remote_time_machine',
    title: 'The Time Machine',
    author: 'H. G. Wells',
    tier: 'cet6',
    glossPer1k: 26.0,
    summaryZh: '科幻经典需联网下载',
    sourceUrl: 'https://gutenberg.example/2',
    downloadUrl: 'https://gutenberg.example/time_machine.epub',
    digest: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
    byteLength: 12345,
  ),
];

void main() {
  test(
    'P1 & Scheme A: verified file extensions and native iOS UIMenu descriptors for Bookshelf + and Source Language',
    () {
      expect(kVerifiedImportExtensions, const <String>['epub', 'txt', 'pdf']);

      final addSections = buildBookshelfNativeMenuSections();
      expect(addSections, hasLength(2));
      expect(
        addSections[0].map((e) => e.title).toList(),
        const <String>['导入文件', '拍照识字', '从相册选取'],
      );
      expect(
        addSections[1].map((e) => e.title).toList(),
        const <String>['精选原著'],
      );
      expect(addSections[0].every((e) => (e.sfSymbol ?? '').isNotEmpty), isTrue);

      final langSections =
          buildSettingsLanguageNativeMenuSections(ReadingLanguage.european);
      expect(langSections, hasLength(1));
      expect(langSections.single, hasLength(5));
      expect(
        langSections.single.where((e) => e.selected).map((e) => e.id).toList(),
        const <String>['eu'],
      );
      expect(
        langSections.single.every((e) => (e.subtitle ?? '').isNotEmpty),
        isTrue,
      );
    },
  );

  testWidgets(
    'P1 Single-Step 4 Actions, Re-Entrancy Guard, Photo Preview, Permission Denial, and Cancel Flows',
    (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      final fakeFiles = _FakeFilePicker();
      final fakeImages = _FakeImagePicker();
      final spyScan = _SpyScanImportService(db: db);

      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              sharedPreferencesProvider.overrideWithValue(prefs),
              v1MigrationBannerProvider.overrideWith((_) async => 0),
              booklistCatalogProvider.overrideWith((_) async => _kTestCatalog),
              libraryFilePickerProvider.overrideWithValue(fakeFiles),
              libraryImagePickerProvider.overrideWithValue(fakeImages),
              scanImportServiceProvider.overrideWithValue(spyScan),
            ],
            child: MaterialApp(
              theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.light),
              home: const LibraryScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1) Double-tapping '+' in the same frame opens ONLY ONE anchored menu
        final addBtn = find.byIcon(CupertinoIcons.add);
        await tester.tap(addBtn);
        await tester.tap(addBtn, warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('p1_anchored_add_menu')), findsOneWidget);

        // Rapidly tapping two options in one frame dispatches ONLY ONE callback after menu closes
        await tester.tap(find.byKey(const Key('p1_action_import_file')));
        await tester.tap(
          find.byKey(const Key('p1_action_camera_ocr')),
          warnIfMissed: false,
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('p1_anchored_add_menu')), findsNothing);
        expect(fakeFiles.calls, 1);
        expect(fakeImages.cameraCalls, 0);

        // 2) Action 2: 拍照识字 -> permission denied shows inline guidance & safely returns
        fakeImages.cameraError = PlatformException(
          code: 'camera_access_denied',
        );
        await tester.tap(addBtn);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('p1_action_camera_ocr')));
        await tester.pumpAndSettle();
        expect(fakeImages.cameraCalls, 1);
        expect(find.text('请在系统设置中允许语渡访问相机后再试。'), findsOneWidget);

        // Camera cancel (`null`) clears banner and stays safely on bookshelf
        fakeImages.cameraError = null;
        fakeImages.nextCameraPath = null;
        await tester.tap(addBtn);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('p1_action_camera_ocr')));
        await tester.pumpAndSettle();
        expect(fakeImages.cameraCalls, 2);
        expect(spyScan.importedBatches, isEmpty);

        // 3) Action 3: 从相册选取 -> system picker -> preview sheet -> remove 1 photo & cancel / confirm
        fakeImages.nextPhotoPaths = const <String>[
          '/tmp/mock_page_1.jpg',
          '/tmp/mock_page_2.jpg',
        ];
        await tester.tap(addBtn);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('p1_action_pick_photos')));
        await tester.pumpAndSettle();

        expect(fakeImages.photoCalls, 1);
        expect(find.byType(PhotoSelectionPreviewSheet), findsOneWidget);
        expect(find.text('开始识字导入（2 页）'), findsOneWidget);

        // Cancel preview -> returns safely to bookshelf with 0 OCR runs
        await tester.tap(find.text(LingferStrings.cancel));
        await tester.pumpAndSettle();
        expect(find.byType(PhotoSelectionPreviewSheet), findsNothing);
        expect(spyScan.importedBatches, isEmpty);

        // Re-open -> remove page 1 -> confirm remaining 1 page
        await tester.tap(addBtn);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('p1_action_pick_photos')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey<String>('p1_photo_remove_1')));
        await tester.pumpAndSettle();
        expect(find.text('开始识字导入（1 页）'), findsOneWidget);

        await tester.tap(find.byKey(const Key('p1_photo_preview_confirm')));
        await tester.pumpAndSettle();
        expect(spyScan.importedBatches, <List<String>>[
          <String>['/tmp/mock_page_2.jpg'],
        ]);

        // 4) Action 4: 精选原著 -> opens BooklistBottomSheet in 1 tap with 本地可用 vs 需下载
        await tester.tap(addBtn);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('p1_action_curated_books')));
        await tester.pumpAndSettle();
        expect(find.byType(BooklistBottomSheet), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(BooklistBottomSheet),
            matching: find.byKey(
              const ValueKey<String>('booklist_avail_gift_magi_local'),
            ),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(BooklistBottomSheet),
            matching: find.byKey(
              const ValueKey<String>(
                'booklist_avail_remote_time_machine_remote',
              ),
            ),
          ),
          findsOneWidget,
        );
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets(
    'P1 Platform & Viewport Matrix: iOS anchored menu (iPhone, iPad Split View, rotation, outside tap, high contrast) vs Android phone bottom menu (system back & nav bar inset) vs Android wide anchored menu',
    (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final db = AppDatabase.inMemory();
      addTearDown(() => tester.runAsync(db.close));

      Widget buildHost({
        required TargetPlatform platform,
        bool highContrast = false,
        EdgeInsets padding = const EdgeInsets.only(top: 44, bottom: 34),
      }) {
        debugDefaultTargetPlatformOverride = platform;
        return ProviderScope(
          key: ValueKey<String>('$platform-$highContrast-${padding.bottom}'),
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            v1MigrationBannerProvider.overrideWith((_) async => 0),
            booklistCatalogProvider.overrideWith((_) async => _kTestCatalog),
          ],
          child: MaterialApp(
            theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.light),
            builder: (ctx, child) => MediaQuery(
              data: MediaQuery.of(ctx).copyWith(
                highContrast: highContrast,
                padding: padding,
              ),
              child: child ?? const SizedBox.shrink(),
            ),
            home: const LibraryScreen(),
          ),
        );
      }

      try {
        // 1) iOS iPad Split View (507x1024) + rotation to landscape + outside tap dismiss
        tester.view.devicePixelRatio = 2.0;
        tester.view.physicalSize = const Size(507 * 2, 1024 * 2);
        await tester.pumpWidget(
          buildHost(platform: TargetPlatform.iOS, highContrast: true),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(CupertinoIcons.add));
        await tester.pumpAndSettle();
        final menuFinder = find.byKey(const Key('p1_anchored_add_menu'));
        expect(menuFinder, findsOneWidget);
        final splitMenuRect = tester.getRect(menuFinder);
        // Compact anchored popover — NEVER a full-screen modal on iPad Split View!
        expect(splitMenuRect.width, lessThanOrEqualTo(250.0));
        expect(splitMenuRect.right, lessThanOrEqualTo(507.0 - 15.0));

        // Rotate to landscape while menu is open -> stays inside screen bounds with zero overflow
        tester.view.physicalSize = const Size(852 * 2, 393 * 2);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final rotatedRect = tester.getRect(menuFinder);
        expect(rotatedRect.bottom, lessThanOrEqualTo(393.0));

        // Tap outside on left side of bookshelf -> dismisses anchored menu cleanly
        await tester.tapAt(const Offset(40, 200));
        await tester.pumpAndSettle();
        expect(menuFinder, findsNothing);

        // 2) Android phone (360x800, 48dp bottom nav bar) -> Material bottom menu + system back
        tester.view.physicalSize = const Size(360 * 2, 800 * 2);
        await tester.pumpWidget(
          buildHost(
            platform: TargetPlatform.android,
            padding: const EdgeInsets.only(top: 28, bottom: 48),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(CupertinoIcons.add));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('p1_material_bottom_add_menu')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('p1_anchored_add_menu')), findsNothing);
        // Action row stays clear of the 48dp Android bottom navigation bar
        final lastActionRect = tester.getRect(
          find.byKey(const Key('p1_action_curated_books')),
        );
        expect(lastActionRect.bottom, lessThanOrEqualTo(800.0 - 48.0));

        // Android system back closes the bottom menu safely
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('p1_material_bottom_add_menu')),
          findsNothing,
        );

        // 3) Android wide / unfolded inner screen (673x841) -> switches to anchored menu
        tester.view.physicalSize = const Size(673 * 2, 841 * 2);
        await tester.pumpWidget(buildHost(platform: TargetPlatform.android));
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(CupertinoIcons.add));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('p1_anchored_add_menu')), findsOneWidget);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets(
    'P1 Discovery Paths: empty shelf, upgraded v1 shelf, filtered empty state shortcuts, offline remote download message, and duplicate catalog guard',
    (tester) async {
      final db = AppDatabase.inMemory();
      final tempDir = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('lingfer_p1_'),
      ))!;
      addTearDown(
        () => tester.runAsync(() async {
          await db.close();
          if (tempDir.existsSync()) {
            await tempDir.delete(recursive: true);
          }
        }),
      );

      final importService = ImportService(
        booksDao: db.booksDao,
        storageDirProvider: () async => Directory('${tempDir.path}/books'),
      );
      final offlineRepo = BooklistRepository(
        importService: importService,
        httpClient: MockClient(
          (_) async => throw const SocketException('Offline'),
        ),
      );

      // Seed an upgraded user's imported PDF (v1 migration banner = 1, 0 catalog books yet)
      await tester.runAsync(
        () => db.into(db.books).insert(
              Book(
                id: 'migrated_pdf_1',
                title: 'Migrated Paper',
                author: 'Author',
                sourceType: 'pdf',
                filePath: 'books/migrated.pdf',
                addedAt: DateTime(2026, 12, 16),
                progressPercent: 0.4,
              ),
            ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            importServiceProvider.overrideWithValue(importService),
            booklistRepositoryProvider.overrideWithValue(offlineRepo),
            v1MigrationBannerProvider.overrideWith((_) async => 1),
            booklistCatalogProvider.overrideWith((_) async => _kTestCatalog),
          ],
          child: const LingferApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(LingferStrings.migratedBooksBanner(1)), findsOneWidget);

      // Switch filter to `精选原著` (currently 0 catalog books) -> shows direct `浏览精选原著 ›` discovery button!
      await tester.tap(find.text(LingferStrings.shelfFilterCatalog));
      await tester.pumpAndSettle();
      expect(find.text(LingferStrings.emptyFilterMessage), findsOneWidget);
      final discoveryBtn = find.byKey(
        const Key('p1_empty_filter_discovery_action'),
      );
      expect(discoveryBtn, findsOneWidget);

      await tester.tap(discoveryBtn);
      await tester.pumpAndSettle();
      expect(find.byType(BooklistBottomSheet), findsOneWidget);

      // Tap remote book while offline -> displays `需要联网下载` safely without closing or crashing
      await tester.tap(find.text('The Time Machine').last);
      await tester.pumpAndSettle();
      expect(find.text('需要联网下载'), findsOneWidget);

      // Add curated book record to DB and verify Booklist marks it `已在书架` and opens existing ID without duplicating
      await tester.runAsync(
        () => db.into(db.books).insert(
              Book(
                id: 'existing_magi_id',
                title: 'The Gift of the Magi',
                author: 'O. Henry',
                sourceType: 'catalog',
                filePath: 'books/magi.epub',
                addedAt: DateTime(2026, 12, 16),
                progressPercent: 0.1,
              ),
            ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('booklist_avail_gift_magi_on_shelf')),
        findsOneWidget,
      );
      final rows = await tester.runAsync(() => db.select(db.books).get());
      expect(rows, hasLength(2));
    },
  );
}
