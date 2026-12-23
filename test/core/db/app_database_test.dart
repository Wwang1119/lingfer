import 'dart:io';

import 'package:drift/drift.dart'
    show DatabaseConnection, Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/tables.dart';
import 'package:lingfer/core/db/vocab_dao.dart';
import 'package:lingfer/features/reader/domain/reading_mode.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as raw_sql;

void main() {
  late AppDatabase db;

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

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

  test('A2 schemaVersion 1 -> 2 migration preserves v1 data and reconciles known vocab to mastered', () async {
    final dir = await Directory.systemTemp.createTemp('lingfer_mig_v1_v2_');
    final dbFile = File(p.join(dir.path, 'v1_snapshot.sqlite'));
    addTearDown(() async {
      if (dir.existsSync()) {
        await dir.delete(recursive: true);
      }
    });

    final raw = raw_sql.sqlite3.open(dbFile.path);
    raw.execute('''
      CREATE TABLE books (
        id TEXT NOT NULL PRIMARY KEY,
        title TEXT NOT NULL,
        author TEXT NOT NULL,
        source_type TEXT NOT NULL,
        file_path TEXT NOT NULL,
        cover_path TEXT,
        added_at INTEGER NOT NULL,
        last_opened_at INTEGER,
        progress_paragraph_id TEXT,
        progress_percent REAL NOT NULL DEFAULT 0.0
      );
      CREATE TABLE chapters (
        id TEXT NOT NULL PRIMARY KEY,
        book_id TEXT NOT NULL,
        "index" INTEGER NOT NULL,
        title TEXT NOT NULL
      );
      CREATE TABLE paragraphs (
        id TEXT NOT NULL PRIMARY KEY,
        book_id TEXT NOT NULL,
        chapter_id TEXT NOT NULL,
        "index" INTEGER NOT NULL,
        text TEXT NOT NULL
      );
      CREATE TABLE known_words (
        lemma TEXT NOT NULL PRIMARY KEY,
        marked_at INTEGER NOT NULL
      );
      CREATE TABLE vocab_entries (
        id TEXT NOT NULL PRIMARY KEY,
        lemma TEXT NOT NULL,
        surface TEXT NOT NULL,
        sentence TEXT NOT NULL,
        book_id TEXT NOT NULL,
        paragraph_id TEXT NOT NULL,
        dict_sense TEXT NOT NULL,
        context_sense TEXT NOT NULL,
        created_at INTEGER NOT NULL
      );
      CREATE TABLE review_states (
        vocab_id TEXT NOT NULL PRIMARY KEY,
        ease REAL NOT NULL,
        interval_days INTEGER NOT NULL,
        repetitions INTEGER NOT NULL,
        due_at INTEGER NOT NULL,
        last_reviewed_at INTEGER
      );
      CREATE TABLE ai_cache (
        key TEXT NOT NULL PRIMARY KEY,
        value TEXT NOT NULL,
        created_at INTEGER NOT NULL
      );
      CREATE TABLE highlights (
        id TEXT NOT NULL PRIMARY KEY,
        book_id TEXT NOT NULL,
        paragraph_id TEXT NOT NULL,
        created_at INTEGER NOT NULL
      );
      INSERT INTO books VALUES ('b1', 'Magi', 'O. Henry', 'epub', '/tmp/m.epub', NULL, 1700000000, NULL, NULL, 0.25);
      INSERT INTO known_words VALUES ('ubiquitous', 1700000100);
      INSERT INTO vocab_entries VALUES ('v1', 'ubiquitous', 'ubiquitous', 'Ubiquitous noise.', 'b1', 'p1', '无所不在的', '', 1700000050);
      INSERT INTO vocab_entries VALUES ('v2', 'austere', 'austere', 'Austere winters.', 'b1', 'p2', '严峻的', '', 1700000060);
      INSERT INTO review_states VALUES ('v1', 2.5, 0, 0, 1700000000, NULL);
      INSERT INTO review_states VALUES ('v2', 2.5, 0, 0, 1700000000, NULL);
      PRAGMA user_version = 1;
    ''');
    raw.close();

    final upgraded = AppDatabase(
      DatabaseConnection(
        NativeDatabase(dbFile),
        closeStreamsSynchronously: true,
      ),
    );
    addTearDown(upgraded.close);

    final booksList = await upgraded.booksDao.getAllBooks();
    expect(booksList, hasLength(1));
    expect(booksList.single.title, 'Magi');
    expect(booksList.single.contentHash, isNull);

    final allVocab = await upgraded.vocabDao.getAllVocabWithSource();
    expect(allVocab, hasLength(2));
    final vUbi = allVocab.firstWhere((e) => e.entry.lemma == 'ubiquitous');
    final vAus = allVocab.firstWhere((e) => e.entry.lemma == 'austere');
    expect(vUbi.entry.status, VocabStatus.mastered);
    expect(vUbi.entry.masteredAt, isNotNull);
    expect(vAus.entry.status, VocabStatus.learning);

    final due = await upgraded.vocabDao.getDueReviews(
      asOf: DateTime.fromMillisecondsSinceEpoch(1800000000 * 1000),
    );
    expect(due.map((d) => d.entry.lemma).toList(), <String>['austere']);
  });

  test('G1 schemaVersion 2 -> 3 migration preserves books/vocab and persists readingMode + showInlineZh', () async {
    final dir = await Directory.systemTemp.createTemp('lingfer_mig_v2_v3_');
    final dbFile = File(p.join(dir.path, 'v2_snapshot.sqlite'));
    addTearDown(() async {
      if (dir.existsSync()) {
        await dir.delete(recursive: true);
      }
    });

    final raw = raw_sql.sqlite3.open(dbFile.path);
    raw.execute('''
      CREATE TABLE books (
        id TEXT NOT NULL PRIMARY KEY,
        title TEXT NOT NULL,
        author TEXT NOT NULL,
        source_type TEXT NOT NULL,
        file_path TEXT NOT NULL,
        cover_path TEXT,
        added_at INTEGER NOT NULL,
        last_opened_at INTEGER,
        progress_paragraph_id TEXT,
        progress_percent REAL NOT NULL DEFAULT 0.0,
        content_hash TEXT
      );
      CREATE TABLE chapters (id TEXT NOT NULL PRIMARY KEY, book_id TEXT NOT NULL, "index" INTEGER NOT NULL, title TEXT NOT NULL);
      CREATE TABLE paragraphs (id TEXT NOT NULL PRIMARY KEY, book_id TEXT NOT NULL, chapter_id TEXT NOT NULL, "index" INTEGER NOT NULL, text TEXT NOT NULL);
      CREATE TABLE known_words (lemma TEXT NOT NULL PRIMARY KEY, marked_at INTEGER NOT NULL);
      CREATE TABLE vocab_entries (
        id TEXT NOT NULL PRIMARY KEY, lemma TEXT NOT NULL, surface TEXT NOT NULL,
        sentence TEXT NOT NULL, book_id TEXT NOT NULL, paragraph_id TEXT NOT NULL,
        dict_sense TEXT NOT NULL, context_sense TEXT NOT NULL, created_at INTEGER NOT NULL,
        status TEXT NOT NULL DEFAULT 'learning', mastered_at INTEGER
      );
      CREATE TABLE review_states (vocab_id TEXT NOT NULL PRIMARY KEY, ease REAL NOT NULL, interval_days INTEGER NOT NULL, repetitions INTEGER NOT NULL, due_at INTEGER NOT NULL, last_reviewed_at INTEGER);
      CREATE TABLE ai_cache (key TEXT NOT NULL PRIMARY KEY, value TEXT NOT NULL, created_at INTEGER NOT NULL);
      CREATE TABLE highlights (id TEXT NOT NULL PRIMARY KEY, book_id TEXT NOT NULL, paragraph_id TEXT NOT NULL, created_at INTEGER NOT NULL);
      INSERT INTO books VALUES ('cat1', 'Walden', 'Thoreau', 'catalog', '/tmp/w.epub', NULL, 1700000000, NULL, NULL, 0.1, 'h1');
      INSERT INTO books VALUES ('pdf1', 'Attention Paper', 'Vaswani', 'pdf', '/tmp/a.pdf', NULL, 1700000010, NULL, NULL, 0.5, 'h2');
      PRAGMA user_version = 2;
    ''');
    raw.close();

    final upgraded = AppDatabase(
      DatabaseConnection(
        NativeDatabase(dbFile),
        closeStreamsSynchronously: true,
      ),
    );
    addTearDown(upgraded.close);

    final catBook = (await upgraded.booksDao.getBookById('cat1'))!;
    final pdfBook = (await upgraded.booksDao.getBookById('pdf1'))!;
    expect(ReadingMode.resolveForBook(catBook), ReadingMode.study);
    expect(ReadingMode.resolveForBook(pdfBook), ReadingMode.reading);

    await upgraded.booksDao.updateBookReadingMode(
      bookId: 'pdf1',
      readingMode: ReadingMode.parallel.storageKey,
      showInlineZh: false,
    );
    final updatedPdf = (await upgraded.booksDao.getBookById('pdf1'))!;
    expect(ReadingMode.resolveForBook(updatedPdf), ReadingMode.parallel);
    expect(updatedPdf.showInlineZh, isFalse);
  });

  test('L3 schemaVersion 4 -> 5 migration preserves review repetitions & unknown provenance for window batch adaptive signals', () async {
    final tmpDir = await Directory.systemTemp.createTemp('lingfer_v4_l3_mig_');
    addTearDown(() async {
      if (tmpDir.existsSync()) await tmpDir.delete(recursive: true);
    });
    final dbFile = File('${tmpDir.path}/lingfer.sqlite');

    final raw = raw_sql.sqlite3.open(dbFile.path);
    raw.execute('''
      CREATE TABLE books (
        id TEXT NOT NULL PRIMARY KEY,
        title TEXT NOT NULL,
        author TEXT NOT NULL DEFAULT '',
        source_type TEXT NOT NULL,
        file_path TEXT NOT NULL,
        cover_path TEXT,
        reading_mode TEXT,
        show_inline_zh INTEGER,
        added_at INTEGER NOT NULL,
        last_opened_at INTEGER,
        progress_paragraph_id TEXT,
        progress_percent REAL NOT NULL DEFAULT 0.0,
        content_hash TEXT
      );
      CREATE TABLE chapters (
        id TEXT NOT NULL PRIMARY KEY,
        book_id TEXT NOT NULL,
        "index" INTEGER NOT NULL,
        title TEXT NOT NULL
      );
      CREATE TABLE paragraphs (
        id TEXT NOT NULL PRIMARY KEY,
        book_id TEXT NOT NULL,
        chapter_id TEXT NOT NULL,
        "index" INTEGER NOT NULL,
        content TEXT NOT NULL
      );
      CREATE TABLE known_words (
        lemma TEXT NOT NULL PRIMARY KEY,
        marked_at INTEGER NOT NULL
      );
      CREATE TABLE vocab_entries (
        id TEXT NOT NULL PRIMARY KEY,
        lemma TEXT NOT NULL,
        surface TEXT NOT NULL,
        sentence TEXT NOT NULL,
        book_id TEXT NOT NULL,
        paragraph_id TEXT NOT NULL,
        dict_sense TEXT NOT NULL,
        context_sense TEXT NOT NULL DEFAULT '',
        sense_source TEXT NOT NULL DEFAULT 'dictionary',
        status TEXT NOT NULL DEFAULT 'learning',
        created_at INTEGER NOT NULL,
        mastered_at INTEGER
      );
      CREATE TABLE vocab_contexts (
        id TEXT NOT NULL PRIMARY KEY,
        vocab_id TEXT NOT NULL,
        surface TEXT NOT NULL,
        sentence TEXT NOT NULL,
        book_id TEXT NOT NULL DEFAULT '',
        book_title_snapshot TEXT NOT NULL DEFAULT '',
        paragraph_id TEXT NOT NULL DEFAULT '',
        context_sense TEXT NOT NULL DEFAULT '',
        sense_source TEXT NOT NULL DEFAULT 'dictionary',
        is_primary INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL
      );
      CREATE TABLE review_states (
        vocab_id TEXT NOT NULL PRIMARY KEY,
        ease REAL NOT NULL DEFAULT 2.5,
        interval_days INTEGER NOT NULL DEFAULT 0,
        repetitions INTEGER NOT NULL DEFAULT 0,
        due_at INTEGER NOT NULL,
        last_reviewed_at INTEGER
      );
      CREATE TABLE highlights (
        id TEXT NOT NULL PRIMARY KEY,
        book_id TEXT NOT NULL,
        paragraph_id TEXT NOT NULL,
        color TEXT NOT NULL DEFAULT 'amber',
        created_at INTEGER NOT NULL
      );
      CREATE TABLE ai_cache (
        key TEXT NOT NULL PRIMARY KEY,
        value TEXT NOT NULL,
        created_at INTEGER NOT NULL
      );
      CREATE TABLE book_migrations (
        book_id TEXT NOT NULL,
        migration_id TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'completed',
        note TEXT NOT NULL DEFAULT '',
        applied_at INTEGER NOT NULL,
        PRIMARY KEY (book_id, migration_id)
      );
      PRAGMA user_version = 4;
    ''');
    raw.execute('''
      INSERT INTO books (id, title, author, source_type, file_path, added_at)
      VALUES ('b1', 'Legacy Paper', 'Author', 'pdf', 'p.pdf', 1733000000);
      INSERT INTO vocab_entries (id, lemma, surface, sentence, book_id, paragraph_id, dict_sense, status, created_at)
      VALUES ('v_steady', 'scrutinize', 'scrutinized', 'Scholars scrutinized results.', 'b1', 'p1', 'v. 仔细审查', 'learning', 1733000100);
      INSERT INTO review_states (vocab_id, ease, interval_days, repetitions, due_at, last_reviewed_at)
      VALUES ('v_steady', 2.6, 8, 3, 1733600000, 1733100000);
      INSERT INTO known_words (lemma, marked_at) VALUES ('ubiquitous', 1733000200);
    ''');
    raw.close();

    preservePreUpgradeDatabaseSnapshotIfNeeded(dbFile);
    expect(File('${dbFile.path}.pre_v5.bak').existsSync(), isTrue);

    final upgraded = AppDatabase(
      DatabaseConnection(
        NativeDatabase(dbFile),
        closeStreamsSynchronously: true,
      ),
    );
    addTearDown(upgraded.close);

    final signals = await upgraded.vocabDao.getAdaptiveSignalsForLemmasBatch(
      const <String>['scrutinize', 'ubiquitous'],
    );
    expect(signals['scrutinize'], isNotNull);
    expect(signals['scrutinize']!.repetitions, 3);
    expect(signals['scrutinize']!.stateSource, VocabStateSource.unknown);
    expect(signals['ubiquitous'], isNotNull);
    expect(signals['ubiquitous']!.stateSource, VocabStateSource.unknown);
  });
}
