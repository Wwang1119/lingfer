import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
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
import 'package:lingfer/features/library/data/scan_recovery.dart';
import 'package:lingfer/features/library/ui/library_screen.dart';
import 'package:lingfer/features/library/ui/photo_selection_preview_sheet.dart';

import 'scan_recovery_test.dart' as fixture;

class _Flow {
  final pages = <String>[];
  final db = AppDatabase.inMemory();
  final dir = Directory.systemTemp.createTempSync('scan-app-');
  late final ScanRecovery recovery;
  late final ai = AiClient(vocabDao: db.vocabDao, proxyUrl: '', appSecret: '');
  late final importer = ImportService(
    booksDao: db.booksDao,
    storageDirProvider: () async => dir,
  );
  late final scanner = ScanImportService(
    importService: importer,
    booksDao: db.booksDao,
    readerDao: db.readerDao,
    aiClient: ai,
    ocrExtractor: (path) async {
      final number = path.split('/').last;
      pages.add(number);
      return 'Page content for $number';
    },
  );
  late final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const LibraryScreen()),
      GoRoute(
        path: '/reader/:id',
        builder: (_, state) =>
            Scaffold(body: Text('reader ${state.pathParameters['id']}')),
      ),
    ],
  );

  Future<void> mount(
    WidgetTester tester, {
    bool original = true,
    bool unavailable = false,
  }) async {
    addTearDown(() async {
      router.dispose();
      ai.dispose();
      await db.close();
      dir.deleteSync(recursive: true);
    });
    await tester.binding.setSurfaceSize(const Size(320, 658));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.runAsync(() async {
      final old = fixture.target;
      final raw = await fixture.interrupted(book: old);
      final prefs = await fixture.fresh(raw);
      if (original) await db.into(db.books).insert(old);
      final files = [
        for (final page in ['A', 'B'])
          File('${dir.path}/$page')..writeAsStringSync('image'),
      ];
      recovery = ScanRecovery(
        preferences: prefs,
        readLost: () async => [
          if (!unavailable) ...files.map((f) => f.path),
          '${dir.path}/expired',
        ],
        now: () => fixture.now,
        cacheDirectory: () async => dir,
      );
      await recovery.start();
      expect(await recovery.forShelf(null), isNotNull);
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          aiClientProvider.overrideWithValue(ai),
          scanImportServiceProvider.overrideWithValue(scanner),
          importServiceProvider.overrideWithValue(importer),
          scanRecoveryProvider.overrideWithValue(recovery),
          booklistCatalogProvider.overrideWith(
            (_) async => const <BooklistItem>[],
          ),
          v1MigrationReportProvider.overrideWith(
            (_) async => const V1MigrationReport(),
          ),
        ],
        child: MaterialApp.router(
          theme: LingferAppTheme.buildMaterialTheme(
            LingferThemeKind.light,
          ).copyWith(platform: TargetPlatform.android),
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.7)),
            child: child!,
          ),
        ),
      ),
    );
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(pages, isEmpty);
    final state = ProviderScope.containerOf(
      tester.element(find.byType(LibraryScreen)),
    ).read(recoveredPhotosProvider);
    expect(
      state.hasValue,
      true,
      reason:
          'Recovered photos ${state.runtimeType} error ${state.error?.runtimeType}',
    );
  }
}

// The picker checkpoint is deliberately loaded via real filesystem IO. A
// completed Future from that zone schedules its callbacks outside FakeAsync.
Future<void> settle(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await settle(tester);
  expect(tester.takeException(), isNull);
}

void main() {
  final review = find.text(LingferShelfStrings.recoveredPreview);
  final confirm = find.byKey(const Key('p1_photo_preview_confirm'));
  testWidgets(
    'only a confirmed reorder appends once to the exact scan and leaves progress intact',
    (tester) async {
      final f = _Flow();
      await f.mount(tester);
      expect(find.textContaining('另有 1 张已失效'), findsOneWidget);
      expect(find.byType(PhotoSelectionPreviewSheet), findsNothing);
      await tap(tester, review);
      expect(
        find.textContaining(
          LingferShelfStrings.recoveredAppend(fixture.target.title),
        ),
        findsOneWidget,
      );
      expect(f.pages, isEmpty);
      await tap(tester, find.text(LingferStrings.cancel));
      expect(f.pages, isEmpty);
      await tap(tester, review);
      await tap(tester, find.byKey(const Key('scan-move-1-1')));
      await tap(tester, confirm);
      expect(f.pages, ['B', 'A']);
      expect(review, findsNothing);
      final books = await f.db.booksDao.getAllBooks();
      expect(books.single.progressPercent, .5);
      expect(
        (await f.db.readerDao.rangeForBook(
          books.single.id,
          0,
          50,
        )).map((p) => p.content),
        ['Page content for B', 'Page content for A'],
      );
      expect(await tester.runAsync(() => f.recovery.forShelf(null)), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('an absent target requires explicit confirmation as a new book', (
    tester,
  ) async {
    final f = _Flow();
    await f.mount(tester, original: false);
    await tap(tester, review);
    expect(
      find.textContaining(LingferShelfStrings.recoveredAppendMissing),
      findsOneWidget,
    );
    expect(f.pages, isEmpty);
    await tap(tester, confirm);
    final books = await f.db.booksDao.getAllBooks();
    expect(books.single.id, isNot(fixture.target.id));
    expect(find.text('reader ${books.single.id}'), findsOneWidget);
    expect(f.pages, ['A', 'B']);
    expect(await tester.runAsync(() => f.recovery.forShelf(null)), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
    'an edition replaced during preview is never modified and no OCR starts',
    (tester) async {
      final f = _Flow();
      await f.mount(tester);
      await tap(tester, review);
      final changed = fixture.target.copyWith(
        addedAt: fixture.target.addedAt.add(const Duration(minutes: 5)),
      );
      await f.db.update(f.db.books).replace(changed);
      await tester.pumpAndSettle();
      await tap(tester, confirm);
      expect(f.pages, isEmpty);
      expect(await f.db.readerDao.countParagraphsForBook(changed.id), 0);
      expect(find.text(LingferShelfStrings.appendLost), findsOneWidget);
      expect(review, findsOneWidget);
      await tap(tester, find.text(LingferShelfStrings.skipRecovered));
      expect(review, findsNothing);
      expect(await tester.runAsync(() => f.recovery.forShelf(null)), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'reclaimed pages show a dismissible notice without exposing paths',
    (tester) async {
      final f = _Flow();
      await f.mount(tester, unavailable: true);
      expect(find.text(LingferShelfStrings.lostSelection), findsOneWidget);
      expect(review, findsNothing);
      expect(find.textContaining(f.dir.path), findsNothing);
      await tap(tester, find.text(LingferShelfStrings.gotIt));
      expect(find.text(LingferShelfStrings.lostSelection), findsNothing);
      expect(f.pages, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
