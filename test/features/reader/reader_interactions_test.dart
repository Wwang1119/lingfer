import 'dart:async';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/features/reader/ui/paragraph_translation_block.dart';
import 'package:lingfer/features/importer/data/import_service.dart';
import 'package:lingfer/features/importer/domain/parsed_document.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/books_dao.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/features/lexicon/domain/sentence_extractor.dart';
import 'package:lingfer/features/reader/ui/connected_word_lookup_sheet.dart';
import 'package:lingfer/features/reader/ui/glossed_paragraph_text.dart';
import 'package:lingfer/features/reader/ui/reader_screen.dart';
import 'package:lingfer/features/reader/ui/reader_toolbar.dart';
import 'package:lingfer/features/reader/ui/selection_floating_capsule.dart';
import 'package:lingfer/shared/widgets/editorial_segmented_bar.dart';

import 'reader_widget_harness.dart';

class _FailOnce extends BooksDao {
  _FailOnce(super.db);
  int attempts = 0;
  @override
  Future<Book?> getBookById(String id) {
    if (attempts++ == 0) throw StateError('synthetic transient read failure');
    return super.getBookById(id);
  }
}

Offset wordCenter(WidgetTester tester, Match word) {
  final render = tester.renderObject<RenderParagraph>(
    find
        .descendant(
          of: find.byType(GlossedParagraphText).first,
          matching: find.byType(RichText),
        )
        .first,
  );
  final box = render
      .getBoxesForSelection(
        TextSelection(baseOffset: word.start, extentOffset: word.end),
      )
      .first;
  return render.localToGlobal(box.toRect().center);
}

void main() {
  const platforms = TargetPlatformVariant({
    TargetPlatform.iOS,
    TargetPlatform.android,
  });

  testWidgets(
    'translation arriving after rotation leaves original text and page anchor intact',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final pending = Completer<http.Response>();
      var requests = 0;
      final ai = AiClient(
        vocabDao: db.vocabDao,
        appSecret: 'dummy',
        proxyUrl: 'https://api.lingfer.cn/v1/ai',
        httpClient: MockClient((req) {
          requests++;
          return pending.future;
        }),
      )..allowAliyunForSession(true);
      addTearDown(ai.dispose);
      await ImportService(booksDao: db.booksDao).persistParsedDocument(
        bookId: 'test',
        filePath: 'book.txt',
        sourceType: 'txt',
        parsed: const ParsedDocument(
          title: 'Sample',
          author: 'Test',
          chapters: [
            ParsedChapter(title: 'Start', paragraphs: ['The river rose.']),
          ],
        ),
      );
      await db.booksDao.setHorizontalPaging('test', true);
      await db.booksDao.updateBookReadingMode(
        bookId: 'test',
        readingMode: 'parallel',
      );
      await open(tester, db, ai: ai, settle: false);
      final text = find.byType(GlossedParagraphText);
      expect(visible(tester).text, 'The river rose.');
      tester.view.physicalSize = const Size(620, 320);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(requests, 1);
      final before = tester.getRect(text);
      expect(
        tester
            .widget<ParagraphTranslationBlock>(
              find.byType(ParagraphTranslationBlock),
            )
            .isLoading,
        isTrue,
      );
      pending.complete(
        http.Response(
          '{"translation_zh":"A much longer translation line. A second sentence. A third and a fourth."}',
          200,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.getRect(text), before);
      expect(visible(tester).sourceOffset, 0);
      expect(
        tester
            .widget<ParagraphTranslationBlock>(
              find.byType(ParagraphTranslationBlock),
            )
            .translationText,
        contains('longer translation'),
      );
      expect(requests, 1);
      await close(tester);
    },
    variant: platforms,
  );

  testWidgets('read failure can retry and does not expose diagnostics', (
    tester,
  ) async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    await seed(db);
    final dao = _FailOnce(db);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          booksDaoProvider.overrideWithValue(dao),
        ],
        child: const MaterialApp(home: ReaderScreen(bookId: 'test')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('暂时无法打开这本书'), findsOneWidget);
    expect(find.textContaining('synthetic'), findsNothing);
    await tap(tester, find.text('重试'));
    expect(visible(tester).text, isNotEmpty);
    expect(dao.attempts, 2);
    await close(tester);
  });

  testWidgets(
    'horizontal text selection blocks turns and system back clears selection',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      await seed(db);
      await open(tester, db, scale: 1.65, size: const Size(320, 620));
      final first = visible(tester);
      final match = RegExp(r'[a-zA-Z]{3,}').firstMatch(first.text)!;
      await tester.longPressAt(wordCenter(tester, match));
      await tester.pumpAndSettle();
      expect(find.byType(SelectionFloatingCapsule), findsOneWidget);
      expect(find.byKey(const Key('reader_margin_next')), findsNothing);
      expect(
        tester
            .widget<IconButton>(
              find.byWidgetPredicate(
                (w) => w is IconButton && w.tooltip == '下一页',
              ),
            )
            .onPressed,
        isNull,
      );
      await tester.dragFrom(const Offset(260, 420), const Offset(-180, 0));
      await tester.pumpAndSettle();
      expect(visible(tester).text, first.text);
      if (find.byType(SelectionFloatingCapsule).evaluate().isNotEmpty) {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(SelectionFloatingCapsule), findsNothing);
      }
      expect(find.byType(ReaderScreen), findsOneWidget);
      await close(tester);
    },
    variant: platforms,
  );

  testWidgets(
    'a canceled system pointer after a long swipe never skips the page',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      await seed(db);
      await open(tester, db);
      final previous = visible(tester).text;
      final gesture = await tester.startGesture(const Offset(275, 388));
      await gesture.moveBy(const Offset(-45, 0));
      await gesture.moveBy(const Offset(-132, 0));
      await tester.pump();
      await gesture.cancel();
      await tester.pumpAndSettle();
      expect(visible(tester).text, previous);
      await close(tester);
    },
    variant: platforms,
  );
  testWidgets(
    'lookup on page two receives the full source sentence and original paragraph id',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      await seed(db);
      await open(tester, db, scale: 1.6, size: const Size(320, 530));
      await tap(tester, find.byTooltip('下一页'));
      final page = visible(tester);
      final first = RegExp(r'[a-zA-Z]{2,}').firstMatch(page.text)!;
      expect(page.sourceOffset, greaterThan(0));
      expect(page.sourceText, story.first);
      await tester.tapAt(wordCenter(tester, first));
      await tester.pumpAndSettle();
      final tapped = tester
          .widget<ConnectedWordLookupSheet>(
            find.byType(ConnectedWordLookupSheet),
          )
          .contextInfo;
      expect(tapped.paragraphId, page.paragraphId);
      expect(tapped.entry?.fullZh, isNotEmpty);
      expect(
        tapped.sentence,
        extractSentenceAroundOffset(
          story.first,
          page.sourceOffset + first.start,
        ),
      );
      expect(tapped.sentence, contains(tapped.surface));
      await close(tester);
    },
    variant: platforms,
  );

  testWidgets(
    'narrow PDF toolbar and reading mode sheet keep actions usable at 200 percent',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: ReaderToolbarOverlay(
              visible: true,
              bookTitle: 'Very long title of this PDF',
              progressPercent: 1,
              glossEnabled: true,
              onBack: () {},
              onOpenToc: () {},
              onOpenTypography: () {},
              onToggleGloss: () {},
              onReadingModeChanged: (_) {},
              trailingAction: PdfModeTogglePill(
                isOriginalLayout: false,
                onChanged: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final id in ['back', 'toc', 'typography', 'gloss']) {
        final button = find.byKey(Key('reader_toolbar_${id}_button'));
        expect(tester.getSize(button).shortestSide, greaterThanOrEqualTo(48));
        expect(button.hitTestable(), findsOneWidget);
      }
      await tap(tester, find.byType(ReadingModeCapsuleButton));
      expect(find.text('选择阅读模式'), findsOneWidget);
      await close(tester);
    },
    variant: platforms,
  );

  testWidgets(
    'segmented drag previews, commits once and cancels without popping',
    (tester) async {
      final commits = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 300,
              child: LingferEditorialSegmentedBar<int>(
                value: 0,
                items: const [
                  EditorialSegmentItem(value: 0, label: 'A'),
                  EditorialSegmentItem(value: 1, label: 'B'),
                  EditorialSegmentItem(value: 2, label: 'C'),
                ],
                onChanged: commits.add,
              ),
            ),
          ),
        ),
      );
      for (final cancel in [true, false]) {
        final g = await tester.startGesture(tester.getCenter(find.text('A')));
        await g.moveBy(const Offset(30, 0));
        await g.moveBy(const Offset(80, 0));
        await g.moveBy(const Offset(80, 0));
        await tester.pump();
        expect(commits, isEmpty);
        if (cancel) {
          await g.cancel();
        } else {
          await g.up();
        }
        await tester.pumpAndSettle();
        expect(commits, cancel ? [] : [2]);
      }
    },
  );
}
