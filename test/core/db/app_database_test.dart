import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/tables.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.inMemory();
  });

  tearDown(() async {
    await db.close();
  });

  test('deterministic paragraph and AI cache keys are stable', () {
    final p1 = ParagraphIdGenerator.generate(
      bookId: 'book-1',
      chapterIndex: 0,
      paragraphIndex: 3,
    );
    final p2 = ParagraphIdGenerator.generate(
      bookId: 'book-1',
      chapterIndex: 0,
      paragraphIndex: 3,
    );
    final p3 = ParagraphIdGenerator.generate(
      bookId: 'book-1',
      chapterIndex: 1,
      paragraphIndex: 3,
    );
    expect(p1, equals(p2));
    expect(p1, isNot(equals(p3)));
    expect(p1.length, 40);

    final c1 = AiCacheKeyGenerator.generate(
      task: 'sense',
      promptVersion: 'v1',
      input: '{"word":"abandon"}',
    );
    expect(c1.length, 64);
  });

  test('books, chapters, paragraphs, progress, and highlights CRUD', () async {
    final now = DateTime.utc(2026, 12, 5, 8);
    const bookId = 'book-alice';
    const chapterId = 'ch-0';
    final paraId0 = ParagraphIdGenerator.generate(
      bookId: bookId,
      chapterIndex: 0,
      paragraphIndex: 0,
    );
    final paraId1 = ParagraphIdGenerator.generate(
      bookId: bookId,
      chapterIndex: 0,
      paragraphIndex: 1,
    );

    await db.booksDao.insertBookWithContent(
      book: BooksCompanion.insert(
        id: bookId,
        title: 'Alice in Wonderland',
        author: 'Lewis Carroll',
        sourceType: 'epub',
        filePath: '/tmp/alice.epub',
        addedAt: now,
      ),
      chapterEntries: <ChaptersCompanion>[
        ChaptersCompanion.insert(
          id: chapterId,
          bookId: bookId,
          index: 0,
          title: 'Chapter I',
        ),
      ],
      paragraphEntries: <ParagraphsCompanion>[
        ParagraphsCompanion.insert(
          id: paraId0,
          bookId: bookId,
          chapterId: chapterId,
          index: 0,
          content: 'Alice was beginning to get very tired.',
        ),
        ParagraphsCompanion.insert(
          id: paraId1,
          bookId: bookId,
          chapterId: chapterId,
          index: 1,
          content: 'So she was considering in her own mind.',
        ),
      ],
    );

    expect(await db.readerDao.countParagraphsForBook(bookId), 2);
    final chapters = await db.readerDao.getChaptersForBook(bookId);
    expect(chapters.single.title, 'Chapter I');

    await db.booksDao.updateReadingProgress(
      bookId: bookId,
      paragraphId: paraId1,
      progressPercent: 0.5,
      openedAt: now.add(const Duration(minutes: 5)),
    );
    final updatedBook = await db.booksDao.getBookById(bookId);
    expect(updatedBook?.progressParagraphId, paraId1);
    expect(updatedBook?.progressPercent, 0.5);

    final addedHighlight = await db.readerDao.toggleHighlight(
      id: 'hl-1',
      bookId: bookId,
      paragraphId: paraId0,
      now: now,
    );
    expect(addedHighlight, isTrue);
    expect(
      await db.readerDao.getHighlightedParagraphIds(bookId),
      contains(paraId0),
    );

    final removedHighlight = await db.readerDao.toggleHighlight(
      id: 'hl-2',
      bookId: bookId,
      paragraphId: paraId0,
      now: now,
    );
    expect(removedHighlight, isFalse);
    expect(await db.readerDao.getHighlightedParagraphIds(bookId), isEmpty);
  });

  test(
    'deleting a book removes chapters, paragraphs, and highlights while preserving vocab with deleted book placeholder',
    () async {
      final now = DateTime.utc(2026, 12, 5, 9);
      const bookId = 'book-gatsby';
      const chapterId = 'ch-gatsby-1';
      final paraId = ParagraphIdGenerator.generate(
        bookId: bookId,
        chapterIndex: 0,
        paragraphIndex: 0,
      );

      await db.booksDao.insertBookWithContent(
        book: BooksCompanion.insert(
          id: bookId,
          title: 'The Great Gatsby',
          author: 'F. Scott Fitzgerald',
          sourceType: 'epub',
          filePath: '/tmp/gatsby.epub',
          addedAt: now,
        ),
        chapterEntries: <ChaptersCompanion>[
          ChaptersCompanion.insert(
            id: chapterId,
            bookId: bookId,
            index: 0,
            title: 'Chapter 1',
          ),
        ],
        paragraphEntries: <ParagraphsCompanion>[
          ParagraphsCompanion.insert(
            id: paraId,
            bookId: bookId,
            chapterId: chapterId,
            index: 0,
            content: 'In my younger and more vulnerable years.',
          ),
        ],
      );

      await db.readerDao.toggleHighlight(
        id: 'hl-g1',
        bookId: bookId,
        paragraphId: paraId,
        now: now,
      );

      await db.vocabDao.addVocabEntryWithInitialReview(
        entry: VocabEntriesCompanion.insert(
          id: 'vocab-1',
          lemma: 'vulnerable',
          surface: 'vulnerable',
          sentence: 'In my younger and more vulnerable years.',
          bookId: bookId,
          paragraphId: paraId,
          dictSense: '易受伤的；脆弱的',
          contextSense: '易受影响的',
          createdAt: now,
        ),
        initialReview: ReviewStatesCompanion.insert(
          vocabId: 'vocab-1',
          ease: 2.5,
          intervalDays: 0,
          repetitions: 0,
          dueAt: now,
        ),
      );

      final beforeDelete = await db.vocabDao.getAllVocabWithSource();
      expect(beforeDelete.single.bookTitle, 'The Great Gatsby');
      expect(beforeDelete.single.bookExists, isTrue);

      await db.booksDao.deleteBookCascade(bookId);

      expect(await db.booksDao.getBookById(bookId), isNull);
      expect(await db.readerDao.getChaptersForBook(bookId), isEmpty);
      expect(await db.readerDao.countParagraphsForBook(bookId), 0);
      expect(await db.readerDao.getHighlightedParagraphIds(bookId), isEmpty);

      final afterDelete = await db.vocabDao.getAllVocabWithSource();
      expect(afterDelete, hasLength(1));
      expect(afterDelete.single.entry.lemma, 'vulnerable');
      expect(
        afterDelete.single.bookTitle,
        LingferStrings.deletedBookPlaceholder,
      );
      expect(afterDelete.single.bookExists, isFalse);

      final due = await db.vocabDao.getDueReviews(asOf: now);
      expect(due, hasLength(1));
      expect(due.single.bookTitle, LingferStrings.deletedBookPlaceholder);
    },
  );

  test('known words and AI cache operations', () async {
    final now = DateTime.utc(2026, 12, 5, 10);
    await db.vocabDao.markWordKnown('Abandon', now);
    expect(await db.vocabDao.getKnownLemmas(), contains('abandon'));

    await db.vocabDao.unmarkWordKnown('abandon');
    expect(await db.vocabDao.getKnownLemmas(), isEmpty);

    await db.vocabDao.putCachedAiResponse(
      key: 'k1',
      jsonValue: '{"sense_zh":"放弃"}',
      createdAt: now,
    );
    expect(await db.vocabDao.getCachedAiResponse('k1'), '{"sense_zh":"放弃"}');

    await db.vocabDao.upsertReviewState(
      ReviewStatesCompanion.insert(
        vocabId: 'v-temp',
        ease: 2.6,
        intervalDays: 6,
        repetitions: 2,
        dueAt: now.add(const Duration(days: 6)),
        lastReviewedAt: Value<DateTime?>(now),
      ),
    );
    expect(await db.vocabDao.getDueReviews(asOf: now), isEmpty);
  });
}
