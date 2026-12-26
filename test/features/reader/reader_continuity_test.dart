import 'dart:convert';
import 'dart:io';

import 'package:lingfer/features/importer/data/v1_migration_service.dart';
import 'package:lingfer/features/importer/data/v1_vocab_migrator.dart';
import 'package:lingfer/features/importer/domain/pdf_reflow_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/features/importer/data/import_service.dart';
import 'package:lingfer/features/importer/domain/parsed_document.dart';
import 'package:lingfer/features/importer/domain/pdf_page_layout.dart';
import 'package:lingfer/features/importer/data/pdf_importer.dart';
import 'package:lingfer/features/lexicon/data/lexicon_repository.dart';
import 'package:lingfer/features/reader/domain/pdf_page_gloss_controller.dart';
import 'package:lingfer/features/reader/domain/reader_session_controller.dart';

void main() {
  late AppDatabase db;
  late ReaderSessionHelper session;
  late List<Paragraph> paragraphs;

  setUp(() async {
    db = AppDatabase.inMemory();
    await ImportService(booksDao: db.booksDao).persistParsedDocument(
      bookId: 'paper',
      sourceType: 'pdf',
      filePath: 'paper.pdf',
      parsed: const ParsedDocument(
        title: 'Paper',
        author: 'Test',
        chapters: [
          ParsedChapter(
            title: 'Places',
            paragraphs: [
              'They sat on the river bank.',
              'She applied for a bank loan.',
              'A third paragraph is here.',
            ],
          ),
        ],
      ),
    );
    session = ReaderSessionHelper(
      booksDao: db.booksDao,
      readerDao: db.readerDao,
    );
    paragraphs = (await session.loadBookWindow(
      bookId: 'paper',
    ))!.windowParagraphs;
  });

  tearDown(() async {
    session.dispose();
    await db.close();
  });

  test(
    'leaving inside the debounce window saves only the latest paragraph',
    () async {
      for (final p in paragraphs.reversed.skip(1)) {
        session.scheduleProgressSave(
          bookId: 'paper',
          topParagraph: p,
          totalBookParagraphs: 3,
        );
      }
      session.scheduleProgressSave(
        bookId: 'paper',
        topParagraph: paragraphs[1],
        totalBookParagraphs: 3,
      );
      session.dispose();
      final saved = await db.booksDao.getBookById('paper');
      expect(saved!.progressParagraphId, paragraphs[1].id);
      expect(saved.progressPercent, .5);
    },
  );

  test(
    'backup captures uncheckpointed WAL changes and replaces a partial backup',
    () {
      final dir = Directory.systemTemp.createTempSync('lingfer_backup_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/old.sqlite');
      final live = sqlite.sqlite3.open(file.path);
      addTearDown(live.close);
      live.execute(
        'PRAGMA journal_mode=WAL; PRAGMA user_version=5; CREATE TABLE story(id TEXT);',
      );
      live.execute("INSERT INTO story VALUES ('latest');");
      final backup = File('${file.path}.pre_v6.bak')
        ..writeAsStringSync('partial');
      preservePreUpgradeDatabaseSnapshotIfNeeded(file, targetVersion: 6);
      final snapshot = sqlite.sqlite3.open(
        backup.path,
        mode: sqlite.OpenMode.readOnly,
      );
      addTearDown(snapshot.close);
      expect(snapshot.select('SELECT id FROM story').single['id'], 'latest');
      expect(snapshot.select('PRAGMA quick_check').single.values.first, 'ok');
      expect(live.select('PRAGMA user_version').single.values.first, 5);
    },
  );

  test(
    'legacy marks survive both layouts, index zero, repeated import and stale highlights',
    () async {
      SharedPreferences.setMockInitialValues({
        'bookmarks_chunk_Notes_四级':
            '[{"i":0,"t":1700000000000},{"i":1},{"i":"bad"}]',
        'bookmark_chunk_Notes_四级': 1,
        'bookmarks_page_Notes_四级': '[{"i":1},{"i":88}]',
        'highlights_page_Notes_四级': '[{"i":88,"x":"Not in this edition"}]',
      });
      final prefs = await SharedPreferences.getInstance();
      final migration = V1LegacyStateMigrator(
        booksDao: db.booksDao,
        readerDao: db.readerDao,
        vocabDao: db.vocabDao,
      );
      for (var i = 0; i < 2; i++) {
        await migration.restoreBookProgressAndMarks(
          prefs: prefs,
          bookId: 'paper',
          candidateStableKeys: ['Notes_四级'],
        );
      }
      final marks = await db.readerDao.getBookmarks('paper');
      expect(marks, hasLength(4));
      expect(marks.every((m) => m.paragraphId == null), isTrue);
      expect(
        marks
            .firstWhere((m) => m.legacyIndex == 0)
            .createdAt
            .millisecondsSinceEpoch,
        1700000000000,
      );
      expect(
        (await db.booksDao.getBookById('paper'))!.progressParagraphId,
        paragraphs.first.id,
      );
      expect(await db.readerDao.getHighlightedParagraphIds('paper'), isEmpty);
      await db.booksDao.deleteBookCascade('paper');
      expect(await db.readerDao.getBookmarks('paper'), isEmpty);
    },
  );

  test(
    'completed v1 migration backfills only once without resurrecting removed marks',
    () async {
      SharedPreferences.setMockInitialValues({
        'lens_shelf_v2': jsonEncode([
          {
            'title': 'Notes',
            'level': 'cet4',
            'source': 'localFile',
            // A container UUID may change. Only the path inside the same
            // app folder establishes that this is still the same document.
            'locator': '/old/Documents/notes.pdf',
          },
        ]),
        kV1MigrationLedgerPrefsKey: jsonEncode({
          'succeededBooks': {'/new/Documents/notes.pdf': 'paper'},
        }),
        'bookmark_page_Notes_四级': 7,
        'progress_topChunk_Notes_四级': 2,
      });
      final prefs = await SharedPreferences.getInstance();
      final migration = V1MigrationService(
        importService: ImportService(booksDao: db.booksDao),
        prefs: prefs,
        booksDao: db.booksDao,
        readerDao: db.readerDao,
        vocabDao: db.vocabDao,
        legacyDirsProvider: () async => throw StateError('no rescan'),
      );
      await migration.runMigration(
        alreadyMigrated: true,
        markMigrated: () async {},
      );
      final mark = (await db.readerDao.getBookmarks('paper')).single;
      expect(mark.legacyIndex, 7);
      await db.readerDao.removeBookmark('paper', mark.id);
      await migration.runMigration(
        alreadyMigrated: true,
        markMigrated: () async {},
      );
      expect(await db.readerDao.getBookmarks('paper'), isEmpty);
      expect((await db.booksDao.getBookById('paper'))!.progressPercent, 0);
    },
  );

  test(
    'physical PDF pages survive reflow, section splits and empty pages',
    () async {
      final parsed = PdfReflowEngine.reflowPages(
        rawPages: [
          'Abstract\nFirst result.\n\nSecond result.',
          '',
          '2 Data\nThird result.',
        ],
        fallbackTitle: 'Paper',
      );
      await ImportService(booksDao: db.booksDao).persistParsedDocument(
        bookId: 'other',
        parsed: parsed,
        sourceType: 'pdf',
        filePath: 'other.pdf',
      );
      expect(
        await db.readerDao.getParagraphsForPdfPage('other', 0),
        hasLength(2),
      );
      expect(await db.readerDao.getParagraphsForPdfPage('other', 1), isEmpty);
      final end = (await db.readerDao.getParagraphsForPdfPage(
        'other',
        2,
      )).single;
      expect(end.content, 'Third result.');
      session.scheduleProgressSave(
        bookId: 'other',
        topParagraph: end,
        totalBookParagraphs: 3,
        pdfPage: 2,
        pdfFraction: .6,
        progressPercent: .75,
      );
      await session.flushProgress();
      final stored = (await db.booksDao.getBookById('other'))!;
      expect(stored.progressPdfPage, 2);
      expect(stored.progressPdfFraction, .6);
      expect(stored.progressPercent, .75);
      expect(stored.progressParagraphId, end.id);
    },
  );

  test('PDF taps on separate senses of bank use the actual sentence', () {
    final controller = PdfPageGlossController(
      pdfPath: 'paper.pdf',
      pdfImporter: const PdfImporter(),
      fallbackParagraphs: paragraphs,
    );
    addTearDown(controller.dispose);
    const text = 'They sat on the river bank. She applied for a bank loan.';
    final layout = PdfPageLayoutData(
      pageIndex: 0,
      pageText: text,
      words: [
        for (final match in RegExp(r'bank').allMatches(text))
          PdfWordBox(
            surface: 'bank',
            x: 0,
            y: 0,
            w: .1,
            h: .1,
            clearanceAbove: 0,
            charStart: match.start,
            charEnd: match.end,
          ),
      ],
    );
    for (var i = 0; i < 2; i++) {
      final ctx = controller.buildTappedWordContext(
        pageIndex: 0,
        layout: layout,
        wordIndex: i,
        lexicon: InMemoryLexiconDataSource(),
      );
      expect(ctx.sentence, paragraphs[i].content);
      expect(ctx.paragraphId, paragraphs[i].id);
    }
  });
}
