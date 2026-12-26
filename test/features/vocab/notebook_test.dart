import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/notebook_rows.dart';
import 'package:lingfer/core/db/vocab_dao.dart';
import 'package:lingfer/features/vocab/data/review_round.dart';
import 'package:lingfer/features/vocab/data/vocab_service.dart';
import 'package:lingfer/features/vocab/domain/vocab_notebook.dart';

import '../learning_sync/learning_journal_test.dart'
    show addEdition, save, vocabulary, date;

void main() {
  late AppDatabase db;
  late VocabDao dao;
  setUp(() {
    db = AppDatabase.inMemory();
    dao = db.vocabDao;
  });
  tearDown(() => db.close());
  Future<VocabNotebook> index() async =>
      VocabNotebook(await dao.readNotebook());
  Future<NotebookResults> find(
    String q, {
    bool mastered = false,
    String? source,
  }) async {
    final hits = await dao.watchNotebookMatches(foldNotebookQuery(q)).first;
    return (await index()).results(
      mastered: mastered,
      source: source,
      query: q,
      hits: hits,
    );
  }

  Future<void> addUses() async {
    await addEdition(db, 'river');
    await db
        .update(db.books)
        .write(const BooksCompanion(title: Value('River tales')));
    await addEdition(db, 'town');
    await (db.update(db.books)..where((b) => b.id.equals('town'))).write(
      const BooksCompanion(title: Value('City tales')),
    );
    final service = vocabulary(db);
    for (final (id, book, sentence, sense) in [
      ('a', 'river', 'They sat on the bank.', '河岸'),
      ('b', 'town', 'The town’s two banks opened on Monday.', '银行'),
      (
        'c',
        'town',
        'The bank issued a low‑risk loan at 4% under case_a.',
        '金融机构',
      ),
    ]) {
      await service.saveWordToVocab(
        lemma: 'bank',
        surface: id == 'b' ? 'banks' : 'bank',
        sentence: sentence,
        bookId: book,
        paragraphId: id,
        dictSense: 'n. 银行；河岸',
        contextSense: sense,
        allowAdditionalContext: true,
        now: date,
      );
    }
  }

  test(
    'direct hit outranks a dictionary fallback and does not change the primary example',
    () async {
      await addUses();
      final display = await index();
      expect(display.learningCount, 1);
      expect(display.sources(date).map((s) => s.totalCount), [1, 1]);
      expect(
        display
            .results(mastered: false, source: 'town')
            .saved
            .single
            .displayTitle,
        'City tales',
      );
      final hit = (await find('银行')).saved.single;
      expect(hit.row.bookId, 'town');
      expect(hit.row.sense, '银行');
      expect(hit.contextCount, 3);
      expect((await find('  BANkS ')).saved.single.row.sense, '银行');
      expect((await find('mOndAy')).saved.single.row.sense, '银行');
      expect(
        (await find('mOndAy')).saved.single.excerpt,
        'The town’s two banks opened on Monday.',
      );
      expect((await find('mOndAy', source: 'river')).count, 0);
      expect(
        (await find('city TALES')).saved.single.displayTitle,
        'City tales',
      );
      expect(
        (await dao.watchCard(hit.row.id).first)!.primaryContext!.bookId,
        'river',
      );
    },
  );

  test(
    'literal search handles apostrophes, hyphens, percent and underscore without patterns',
    () async {
      await addUses();
      for (final needle in ["town's", 'low-risk', '%', 'case_a', '_']) {
        expect(
          (await find(needle)).saved.single.row.bookId,
          'town',
          reason: needle,
        );
      }
      for (final needle in ['caseXa', '%%', '%bank%', "' OR 1=1 --"]) {
        expect((await find(needle)).count, 0, reason: needle);
      }
    },
  );
  test(
    'known-only sources are filterable and an old Undo cannot relearn a new saved card',
    () async {
      await dao.markWordKnown(
        'bank',
        date,
        bookId: 'A',
        bookTitle: 'Paper A',
        surface: 'banks',
      );
      final snapshot = await index();
      final source = snapshot.sources(date).single;
      expect(source.totalCount, 1);
      expect(source.learningCount, 0);
      expect(source.title, 'Paper A');
      final marker = (await find(
        'BANKS',
        mastered: true,
        source: 'A',
      )).known.single;
      await save(db);
      final svc = vocabulary(db);
      await svc.markWordKnownOrMastered('bank');
      await expectLater(
        svc.undoStandalone(marker),
        throwsA(isA<ReviewSnapshotChanged>()),
      );
      expect((await dao.getVocabWithSourceByLemma('bank'))!.isMastered, isTrue);
      expect((await index()).known, isEmpty);
    },
  );
  test(
    'a learning card without a schedule is counted once and repaired by its grade',
    () async {
      await save(db);
      await db.delete(db.reviewStates).go();
      expect((await dao.watchReviewSchedule(date).first).count, 1);
      expect((await index()).sources(date).single.dueCount, 1);
      final round = await ReviewRound.load(vocabulary(db), now: date);
      expect(round.current.item.reviewState, isNull);
      expect(
        await round.answer(correct: true, now: date),
        ReviewResult.answered,
      );
      expect((await dao.watchReviewSchedule(date).first).count, 0);
      expect((await db.select(db.reviewStates).getSingle()).repetitions, 1);
    },
  );

  test(
    'a snapshot-only title remains selectable after the book has disappeared',
    () async {
      await save(db);
      await db
          .update(db.vocabContexts)
          .write(
            const VocabContextsCompanion(
              bookId: Value(''),
              bookTitleSnapshot: Value('Lost book'),
            ),
          );
      final bucket = (await index()).sources(date).single;
      expect(bucket.sourceKey, 'title:Lost book');
      final hit = (await find('lost', source: bucket.sourceKey)).saved.single;
      expect(hit.displayTitle, 'Lost book');
      final review = await ReviewRound.load(
        vocabulary(db),
        source: bucket.sourceKey,
        now: date,
      );
      expect(review.current.example!.id, hit.row.usageId);
    },
  );

  test(
    '5000 cards use brief fields, yet search can find a word deep in a long example',
    () async {
      await db.customStatement("""
      WITH RECURSIVE words(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM words WHERE i<5000)
      INSERT INTO vocab_entries (id,lemma,surface,sentence,book_id,paragraph_id,dict_sense,context_sense,created_at)
      SELECT 'card'||i,'word'||i,'word'||i,printf('%01000d',i)||' ending '||i,'A','p',printf('%0500d',i),'',1600000000+i FROM words
    """);
      final rows = await dao.readNotebook();
      expect(rows.rows, hasLength(5000));
      expect(rows.rows.every((r) => r.sense.length <= 160), isTrue);
      expect(
        rows.rows.last.created,
        DateTime.fromMillisecondsSinceEpoch(1600000001000),
      );
      final found = (await find('ending 4987')).saved.single;
      expect(found.row.lemma, 'word4987');
      expect(found.contextCount, 0);
      expect(found.excerpt, endsWith('ending 4987'));
      expect(found.excerpt!.length, lessThanOrEqualTo(66));
      expect(
        (await dao.watchCard(found.row.id).first)!.entry.sentence,
        endsWith('ending 4987'),
      );
    },
  );
}
