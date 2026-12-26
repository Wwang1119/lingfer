import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/router.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/features/reader/domain/reader_focus.dart';
import 'package:lingfer/features/reader/ui/glossed_paragraph_text.dart';
import 'package:lingfer/features/reader/ui/reader_screen.dart';
import 'package:lingfer/features/vocab/domain/vocab_passage.dart';
import 'package:lingfer/features/vocab/domain/vocab_source_resolver.dart';

import '../learning_sync/learning_journal_test.dart' show addEdition, save;
import 'reader_widget_harness.dart';

void main() {
  const quote = 'The river bank is green.';
  VocabPassage query(String text, [String target = 'bank']) =>
      VocabPassage(sentence: text, surface: target, lemma: target);

  test(
    'a unique reference resolves through quotes, soft hyphens and line breaks',
    () {
      const paragraph =
          '📝 The BANK approved a loan.  “The  river\n ba\u00adnk is green.”';
      final focus = query(quote).locate(paragraph)!;
      expect(focus.start, paragraph.indexOf('ba\u00adnk'));
      expect(focus.word, 'ba\u00adnk');
      const wrapped = 'Now: a signifi-\ncant 5% drop.';
      final split = query(
        'A significant 5% drop.',
        'significant',
      ).locate(wrapped)!;
      expect(split.start, wrapped.indexOf('signifi'));
      expect(split.word, 'signifi-\ncant');
    },
  );

  test(
    'ambiguous repetitions and stale links never mark a convenient first occurrence',
    () {
      expect(query(quote).locate('$quote $quote'), isNull);
      expect(query('Bank or bank?').locate('Bank or bank?'), isNull);
      expect(ReaderFocus.validatedWord('Bank or bank?', 'bank', null), isNull);
      expect(ReaderFocus.validatedWord(quote, 'bank', -1), isNull);
      expect(ReaderFocus.validatedWord(quote, 'bank', quote.length), isNull);
      expect(ReaderFocus.validatedWord(quote, 'bank', 0), isNull);
      expect(
        ReaderFocus.validatedWord(quote, 'bank', null)?.start,
        quote.indexOf('bank'),
      );
    },
  );

  test('only slices containing source characters get the flash', () {
    const flash = ReaderFocus('ref', TextRange(start: 12, end: 16));
    expect(flash.inSlice('other', 0, 80), isNull);
    expect(flash.inSlice('ref', 1, 12), isNull);
    expect(flash.inSlice('ref', 16, 44), isNull);
    expect(
      flash.inSlice('ref', 4, 14)?.range,
      const TextRange(start: 8, end: 10),
    );
    expect(
      flash.inSlice('ref', 14, 33)?.range,
      const TextRange(start: 0, end: 2),
    );
  });

  const platforms = TargetPlatformVariant({
    TargetPlatform.iOS,
    TargetPlatform.android,
  });
  for (final horizontal in [true, false]) {
    testWidgets(
      'review source shows the river meaning in a long ${horizontal ? "paginated" : "scrolling"} paragraph',
      (tester) async {
        final db = AppDatabase.inMemory();
        addTearDown(db.close);
        final paragraph =
            'The bank made a loan. ${'They spent the whole afternoon outside. ' * 42}$quote ${'The sun came out again. ' * 12}';
        await addEdition(db, 'test', text: paragraph);
        if (horizontal) await db.booksDao.setHorizontalPaging('test', true);
        await save(db, book: 'test', paragraph: 'test-p');
        final item = (await db.vocabDao.getAllVocabWithSource()).single;
        final target = await VocabSourceResolver.resolveJump(
          booksDao: db.booksDao,
          readerDao: db.readerDao,
          vocabDao: db.vocabDao,
          vocabId: item.entry.id,
          contextId: item.primaryContext!.id,
          bookId: 'test',
          paragraphId: 'test-p',
          sentence: quote,
          surface: 'bank',
          lemma: 'bank',
          fallbackTitle: 'Book',
        );
        expect(target.canJump, isTrue);
        final expected = paragraph.lastIndexOf('bank');
        expect(target.wordOffset, expected);
        final route = Uri.parse(
          LingferRoutes.readerPath(
            'test',
            paragraphId: target.paragraphId,
            highlightWord: target.highlightWord,
            wordOffset: target.wordOffset,
          ),
        );
        expect(route.queryParameters['at'], '$expected');
        expect(
          route.queryParameters.values.join(' '),
          isNot(contains('river')),
        );
        await open(
          tester,
          db,
          screen: ReaderScreen(
            bookId: 'test',
            initialParagraphId: target.paragraphId,
            initialHighlightWord: target.highlightWord,
            initialWordOffset: target.wordOffset,
          ),
          size: const Size(320, 570),
          scale: 1.35,
        );
        final view = find.byWidgetPredicate(
          (w) => w is GlossedParagraphText && w.isFlashing,
        );
        expect(view, findsOneWidget);
        final text = tester.widget<GlossedParagraphText>(view);
        final range = text.flashingWordRange!;
        expect(range.start + text.sourceOffset, expected);
        expect(text.text.substring(range.start, range.end), 'bank');
        final rich = find.descendant(
          of: view,
          matching: find.byWidgetPredicate(
            (w) => w is RichText && w.text.toPlainText() == text.text,
          ),
        );
        final render = tester.renderObject<RenderParagraph>(rich);
        final boxes = render.getBoxesForSelection(
          TextSelection(baseOffset: range.start, extentOffset: range.end),
        );
        expect(boxes, isNotEmpty);
        final point = render.localToGlobal(boxes.first.toRect().center);
        expect(point.dy, inInclusiveRange(0, 570));
        expect(point.dx, inInclusiveRange(0, 320));
        await tester.pump(const Duration(seconds: 3));
        expect(view, findsNothing);
        expect(tester.takeException(), isNull);
        await close(tester);
      },
      variant: platforms,
    );
  }
}
