import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/features/reader/domain/reader_location.dart';
import 'package:lingfer/features/reader/domain/reader_session_controller.dart';
import 'package:lingfer/features/reader/ui/reader_contents_sheet.dart';
import 'package:lingfer/shared/widgets/bottom_sheet_shell.dart';

const chapterSearch = Key('reader_chapter_search');
const locateChapter = Key('reader_locate_chapter');

Future<void> showChapters(
  WidgetTester tester, {
  required Size size,
  required double scale,
  required ValueChanged<int> onChapter,
  bool extras = false,
  TargetPlatform? platform,
  Key? boundary,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  final db = AppDatabase.inMemory();
  addTearDown(db.close);
  const p = Paragraph(
    id: 'p',
    bookId: 'b',
    chapterId: 'c176',
    index: 176,
    content: 'A reading position.',
  );
  final window = ReaderWindowData(
    book: Book(
      id: 'b',
      title: 'A long book',
      author: 'A reader',
      sourceType: 'epub',
      filePath: 'book.epub',
      addedAt: DateTime(2026),
      progressPercent: .74,
    ),
    chapters: List.generate(
      240,
      (i) => Chapter(
        index: i,
        id: 'c$i',
        bookId: 'b',
        title: switch (i) {
          125 || 153 => 'A Quiet Evening',
          176 => 'Chapter 177 · On the River',
          177 => 'Chapter 178 · The Orchard',
          _ => 'Chapter ${i + 1}',
        },
      ),
    ),
    activeChapterIndex: 176,
    windowParagraphs: const [p],
    totalBookParagraphs: 240,
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
      child: RepaintBoundary(
        key: boundary,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: LingferAppTheme.buildMaterialTheme(
            platform == TargetPlatform.iOS
                ? LingferThemeKind.light
                : LingferThemeKind.dark,
          ).copyWith(platform: platform),
          builder: (ctx, child) => MediaQuery(
            data: MediaQuery.of(
              ctx,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () => LingferBottomSheetShell.show<void>(
                    context: context,
                    builder: (_) => ReaderContentsSheet(
                      window: window,
                      location: const ReaderLocation(p),
                      onChapter: onChapter,
                      onBookmark: (_) {},
                      onReturn: extras ? () {} : null,
                      onGuide: extras ? () {} : null,
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}
