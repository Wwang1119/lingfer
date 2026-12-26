import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/features/importer/data/import_service.dart';
import 'package:lingfer/features/importer/domain/parsed_document.dart';
import 'package:lingfer/features/reader/domain/reader_location.dart';
import 'package:lingfer/features/reader/domain/reader_session_controller.dart';
import 'package:lingfer/features/reader/ui/reader_contents_sheet.dart';
import 'package:lingfer/features/reader/ui/reader_screen.dart';

Future<String> _seed(
  AppDatabase db, {
  int chapters = 12,
  int count = 3,
}) => ImportService(booksDao: db.booksDao).persistParsedDocument(
  bookId: 'book',
  filePath: 'book.epub',
  sourceType: 'epub',
  parsed: ParsedDocument(
    title: 'The Long Road',
    author: 'A. Reader',
    chapters: List.generate(
      chapters,
      (i) => ParsedChapter(
        title: 'Chapter ${i + 1}',
        paragraphs: List.generate(
          count,
          (j) => 'Section ${i + 1}.$j. The river flows steadily past the bank.',
        ),
      ),
    ),
  ),
);

void main() {
  test(
    'global indices stay ordered across chapters 9–11 and window boundaries',
    () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      await _seed(db, chapters: 45, count: 24);
      final session = ReaderSessionHelper(
        booksDao: db.booksDao,
        readerDao: db.readerDao,
      );
      addTearDown(session.dispose);
      var w = (await session.loadBookWindow(
        bookId: 'book',
        targetChapterIndex: 10,
      ))!;
      expect(
        w.windowParagraphs.map((p) => p.index),
        orderedEquals(List.generate(72, (i) => 216 + i)),
      );
      for (final index in [285, 350, 810, 1079, 870, 2, 0]) {
        w = await session.windowAround(w, index);
        expect(w.at(index)?.index, index);
        expect(w.windowParagraphs.length, lessThanOrEqualTo(180));
        expect(w.at(w.lastIndex + 1), isNull);
        expect(w.at(w.firstIndex - 1), isNull);
      }
    },
  );

  test(
    'opening a single large chapter loads a bounded window at the saved anchor',
    () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      await _seed(db, chapters: 1, count: 1400);
      final session = ReaderSessionHelper(
        booksDao: db.booksDao,
        readerDao: db.readerDao,
      );
      addTearDown(session.dispose);
      final anchor = (await db.readerDao.getParagraphsForBookPaginated(
        bookId: 'book',
        limit: 1,
        offset: 1122,
      )).single;
      final window = (await session.loadBookWindow(
        bookId: 'book',
        targetParagraphId: anchor.id,
      ))!;
      expect(window.windowParagraphs.length, lessThanOrEqualTo(300));
      expect(window.windowParagraphs[window.initialScrollIndex].id, anchor.id);
      expect(window.totalBookParagraphs, 1400);
    },
  );

  final platforms = const TargetPlatformVariant(<TargetPlatform>{
    TargetPlatform.iOS,
    TargetPlatform.android,
  });
  testWidgets(
    'bookmarks support create, confirm position, delete and text scaling',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 620);
      addTearDown(tester.view.reset);
      final db = AppDatabase.inMemory();
      final session = ReaderSessionHelper(
        booksDao: db.booksDao,
        readerDao: db.readerDao,
      );
      addTearDown(db.close);
      addTearDown(session.dispose);
      await _seed(db);
      final window = (await session.loadBookWindow(bookId: 'book'))!;
      final current = ReaderLocation(window.windowParagraphs.first);
      ReadingBookmark? selected;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.dark),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => MediaQuery(
                      data: MediaQuery.of(
                        context,
                      ).copyWith(textScaler: const TextScaler.linear(1.45)),
                      child: ReaderContentsSheet(
                        window: window,
                        location: current,
                        onChapter: (_) {},
                        onBookmark: (m) => selected = m,
                      ),
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      Future<void> tap(Finder f) async {
        await tester.tap(f);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      await tap(find.text('open'));
      await tap(find.text('书签'));
      await tap(find.byKey(const Key('reader_add_bookmark')));
      expect(await db.readerDao.getBookmarks('book'), hasLength(1));
      expect(find.text('当前位置已有书签'), findsOneWidget);
      await tap(find.textContaining('Section 1.0'));
      expect(selected!.paragraphId, current.paragraph.id);
      await tap(find.text('open'));
      await tap(find.text('书签'));
      await tap(find.byTooltip('删除书签'));
      await tap(find.text('删除'));
      expect(await db.readerDao.getBookmarks('book'), isEmpty);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
    variant: platforms,
  );

  testWidgets(
    'contents jumps outside the loaded chapters and returns to the source',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 620);
      addTearDown(tester.view.reset);
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      await _seed(db, count: 12);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.dark),
            home: const ReaderScreen(bookId: 'book'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> openContents() async {
        await tester.tapAt(const Offset(4, 310));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('reader_toolbar_toc_button')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      await openContents();
      await tester.tap(find.text('Chapter 5'));
      await tester.pumpAndSettle();
      await openContents();
      final sheet = tester.widget<ReaderContentsSheet>(
        find.byType(ReaderContentsSheet),
      );
      expect(sheet.location.paragraph.content, startsWith('Section 5.0'));
      await tester.tap(find.text('回到跳转前的位置'));
      await tester.pumpAndSettle();
      await openContents();
      final back = tester.widget<ReaderContentsSheet>(
        find.byType(ReaderContentsSheet),
      );
      expect(back.location.paragraph.content, startsWith('Section 1.0'));
      expect(find.text('回到跳转前的位置'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
    variant: platforms,
  );

  testWidgets(
    'reader scrolls beyond its two opening chapters and saves the last visible anchor',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 660);
      addTearDown(tester.view.reset);
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      await _seed(db);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.light),
            home: const ReaderScreen(bookId: 'book'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (var i = 0; i < 5; i++) {
        await tester.dragFrom(const Offset(195, 520), const Offset(0, -345));
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      final id = (await db.booksDao.getBookById('book'))!.progressParagraphId;
      final restored = (await db.readerDao.getParagraphById(id!))!;
      expect(restored.index, greaterThan(6));
    },
    variant: platforms,
  );
}
