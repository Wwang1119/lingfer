import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/features/importer/domain/parsed_document.dart';
import 'package:lingfer/features/paper_guide/data/paper_indexer.dart';
import 'package:lingfer/features/paper_guide/ui/paper_guide_sheet.dart';
import 'package:lingfer/features/reader/ui/reader_contents_sheet.dart';
import 'package:lingfer/features/reader/ui/reader_screen.dart';
import 'package:lingfer/features/reader/ui/reflow_paragraph_viewport.dart';

import 'paper_fixture.dart';

final guideScroll = find
    .descendant(
      of: find.byType(PaperGuideSheet),
      matching: find.byType(Scrollable),
    )
    .first;

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

void main() {
  const platforms = TargetPlatformVariant({
    TargetPlatform.android,
    TargetPlatform.iOS,
  });
  late AppDatabase db;
  setUp(() => db = AppDatabase.inMemory());
  tearDown(() => db.close());
  void screen(WidgetTester tester, Size size) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
  }

  testWidgets(
    'contents to remote paragraph, return to the same guide clue, then recover reading position',
    (tester) async {
      screen(tester, const Size(390, 812));
      final book = await addPaper(db, middle: 500);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.sepia),
            home: ReaderScreen(bookId: book.id),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> contents() async {
        await tester.tapAt(const Offset(4, 360));
        await tester.pumpAndSettle();
        await _tap(tester, find.byKey(const Key('reader_toolbar_toc_button')));
      }

      await contents();
      await _tap(tester, find.byKey(const Key('paper_guide_entry')));
      final last = find.byKey(const Key('paper_source_limits'));
      await tester.scrollUntilVisible(last, 250, scrollable: guideScroll);
      await tester.pumpAndSettle();
      final y = tester.getTopLeft(last).dy;
      await tester.tap(last);
      await tester.pumpAndSettle();
      expect(find.byType(PaperGuideSheet), findsNothing);
      final viewport = tester.widget<ReflowParagraphViewport>(
        find.byType(ReflowParagraphViewport),
      );
      final line = await db.readerDao.getParagraphById(
        viewport.flashingParagraphId!,
      );
      expect(line?.content, sampleLimit);
      expect(line?.index, 504);
      await _tap(tester, find.byKey(const Key('paper_return')));
      expect(tester.getTopLeft(last).dy, closeTo(y, 2));
      await _tap(tester, find.byTooltip('关闭导读'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(PaperGuideSheet), findsOneWidget);
      await _tap(tester, find.byTooltip('关闭导读'));
      await _tap(tester, find.byKey(const Key('paper_dismiss_return')));
      await contents();
      await _tap(tester, find.text('回到跳转前的位置'));
      await contents();
      expect(
        tester
            .widget<ReaderContentsSheet>(find.byType(ReaderContentsSheet))
            .location
            .paragraph
            .content,
        sampleIssue,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
    variant: platforms,
  );

  Future<void> mount(
    WidgetTester tester,
    Book book,
    PaperVisit visit, {
    double scale = 1.4,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.dark),
        builder: (c, w) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
          child: w!,
        ),
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: PaperGuideSheet(
              book: book,
              repository: PaperIndexer(db),
              visit: visit,
              pageCount: () async => 10,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'scope is local and reversible on a narrow phone and in landscape',
    (tester) async {
      screen(tester, const Size(320, 640));
      final visit = PaperVisit();
      final book = await addPaper(db);
      await mount(tester, book, visit);
      expect(find.textContaining('3、5–6、9–10'), findsOneWidget);
      await _tap(tester, find.text('章节'));
      await _tap(tester, find.byKey(const Key('paper_abstract')));
      expect(visit.sections, {0});
      await _tap(tester, find.text('线索'));
      expect(find.textContaining('仅摘要'), findsOneWidget);
      await _tap(tester, find.text('图表'));
      expect(find.textContaining('没有识别到图表'), findsOneWidget);
      await _tap(tester, find.text('章节'));
      await _tap(tester, find.text('全部'));
      await _tap(tester, find.text('图表'));
      expect(find.textContaining('Figure 2.'), findsOneWidget);
      tester.view.physicalSize = const Size(670, 320);
      await tester.pumpAndSettle();
      await _tap(tester, find.text('线索'));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
    variant: platforms,
  );

  testWidgets('deleted documents cannot open stale evidence', (tester) async {
    screen(tester, const Size(390, 812));
    final book = await addPaper(db);
    await mount(tester, book, PaperVisit(), scale: 1);
    await db.booksDao.deleteBookCascade(book.id);
    await _tap(tester, find.byKey(const Key('paper_source_question')));
    expect(find.textContaining('不再一致'), findsOneWidget);
    expect(find.text('重新识别'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'no-text view explains offline OCR without suggesting fictitious evidence',
    (tester) async {
      screen(tester, const Size(320, 568));
      final book = await addPaper(
        db,
        chapters: const [
          ParsedChapter(
            title: '扫描页',
            paragraphs: ['', ''],
            sourcePdfPages: [0, 1],
          ),
        ],
      );
      await mount(tester, book, PaperVisit());
      expect(find.textContaining('没有可解析的正文'), findsOneWidget);
      expect(find.textContaining('本机识字'), findsOneWidget);
      expect(find.text('线索'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
