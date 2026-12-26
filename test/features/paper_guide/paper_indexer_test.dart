import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/features/importer/domain/parsed_document.dart';
import 'package:lingfer/features/paper_guide/data/paper_indexer.dart';
import 'package:lingfer/features/paper_guide/domain/paper_index.dart';

import 'paper_fixture.dart';

void main() {
  late AppDatabase db;
  late PaperIndexer reader;
  setUp(() {
    db = AppDatabase.inMemory();
    reader = PaperIndexer(db);
  });
  tearDown(() => db.close());

  test(
    'traceable body, decimals, units and the negative result after 4000 paragraphs',
    () async {
      final book = await addPaper(db, middle: 4035);
      final batches = <int>[];
      final index = await reader.scan(
        book,
        physicalPages: 10,
        onProgress: (read, total) => batches.add(read),
      );
      expect(index.paragraphCount, 4041);
      expect(batches.last, 4041);
      expect(batches, hasLength(43));
      expect(index.sections, hasLength(5));
      expect(index.sections[2].level, 2);
      expect(index.sections[2].captions.single.text, startsWith('Figure 2.'));
      expect(index.missingPageLabel, '3、5–6、9–10');
      expect(index.hasFormula, isTrue);
      final all = index.select();
      expect(all.hints[PaperTopic.question]!.text, sampleIssue);
      expect(all.hints[PaperTopic.methods]!.text, sampleMethod);
      expect(all.hints[PaperTopic.findings]!.text, sampleResult);
      expect(all.hints[PaperTopic.limits]!.text, sampleLimit);
      expect(all.hints[PaperTopic.limits]!.anchor.index, 4039);
      expect(all.recommended, hasLength(3));
      for (final line in all.hints.values) {
        final p = await reader.resolve(index, line);
        expect(p.content.substring(line.start, line.end), line.text);
      }
      expect(all.hints[PaperTopic.findings]!.start, 'Control study. '.length);
      expect(index.select(index.abstracts.toSet()).hints.keys, [
        PaperTopic.question,
      ]);
      expect(index.select({1, 3}).hints.keys, [
        PaperTopic.methods,
        PaperTopic.limits,
      ]);
      expect(() => index.select({1, 99}), throwsA(isA<PaperChanged>()));
      expect(() => index.select({}), throwsA(isA<PaperChanged>()));
      final second = await reader.scan(book, batchSize: 192, physicalPages: 10);
      expect(second.version, index.version);
    },
  );

  test(
    'old imports get paragraph labels, independent captions, and no invented page numbers',
    () async {
      final book = await addPaper(
        db,
        chapters: const [
          ParsedChapter(
            title: 'Document',
            paragraphs: [
              '摘要',
              '本研究旨在检验阅读习惯的稳定性。',
              '1 研究方法',
              '采用双盲随机分组，共纳入 120 人。',
              '2 结果',
              '图 2. 我们发现 60% 的变化。',
              '研究结果显示两组无显著差异。',
              '3 局限性',
              '本研究受样本量较小的限制，不能推广至所有人群。',
            ],
          ),
        ],
      );
      final index = await reader.scan(book, physicalPages: 14);
      expect(index.hasUnmappedText, isTrue);
      expect(index.gaps, isEmpty);
      expect(index.sections.length, 4);
      final view = index.select();
      expect(view.hints[PaperTopic.question]!.anchor.label, '第 1 章 · 第 2 段');
      expect(view.hints[PaperTopic.findings]!.text, '研究结果显示两组无显著差异。');
      expect(view.hints[PaperTopic.limits]!.text, contains('不能推广'));
      expect(index.sections[2].captions, hasLength(1));
      expect(index.abstracts, [0]);
    },
  );

  test(
    'image-only pages have no selectable text and no phantom source lines',
    () async {
      final book = await addPaper(
        db,
        chapters: const [
          ParsedChapter(
            title: '扫描页',
            paragraphs: ['', '', ''],
            sourcePdfPages: [0, 1, 2],
          ),
        ],
      );
      final index = await reader.scan(book, physicalPages: 3);
      expect(index.hasText, isFalse);
      expect(index.missingPageLabel, '1–3');
      expect(index.select().hints, isEmpty);
      expect(index.select().recommended, isEmpty);
    },
  );

  test(
    'interruption cancels the next batch with no progress or AI writes',
    () async {
      final book = await addPaper(db, middle: 400);
      int done = 0;
      await expectLater(
        reader.scan(
          book,
          batchSize: 8,
          onProgress: (n, total) => done = n,
          cancelled: () => done > 0,
        ),
        throwsA(isA<PaperScanCancelled>()),
      );
      expect(done, 8);
      expect(await db.booksDao.getBookById(book.id), book);
      expect(await db.select(db.aiCache).get(), isEmpty);
    },
  );

  test(
    'stale edits, forged quotes, deletion and same-name reimport cannot jump',
    () async {
      final book = await addPaper(db);
      final index = await reader.scan(book, physicalPages: 8);
      final line = index.select().hints[PaperTopic.findings]!;
      final changed = throwsA(isA<PaperChanged>());
      await expectLater(
        reader.resolve(
          index,
          PaperSourceLine(line.anchor, line.start, 'Edited conclusion'),
        ),
        changed,
      );
      await db.customStatement('UPDATE paragraphs SET text=? WHERE id=?', [
        'Different.',
        line.anchor.id,
      ]);
      await expectLater(reader.resolve(index, line), changed);
      await db.booksDao.deleteBookCascade(book.id);
      await expectLater(reader.resolve(index, line), changed);
      await addPaper(db, edition: 'another edition');
      await expectLater(reader.resolve(index, line), changed);
    },
  );
}
