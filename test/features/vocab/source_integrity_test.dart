import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/vocab_dao.dart';
import 'package:lingfer/features/vocab/domain/vocab_source_resolver.dart';

import '../learning_sync/learning_journal_test.dart' show addEdition, save;

void main() {
  late AppDatabase db;
  const quote = 'The river bank is green.';
  const candidate = 'new';
  setUp(() async {
    db = AppDatabase.inMemory();
    await save(db);
  });
  tearDown(() => db.close());
  Future<Paragraph?> find({
    String sentence = quote,
    String preferred = '',
    String word = 'bank',
  }) => VocabSourceResolver.findReliableParagraphInBook(
    readerDao: db.readerDao,
    bookId: candidate,
    preferredParagraphId: preferred,
    sentence: sentence,
    surface: word,
    lemma: word,
  );
  Future<VocabWithSource> card() async =>
      (await db.vocabDao.getAllVocabWithSource()).single;
  Future<SourceJumpResolution> relink(VocabWithSource original) =>
      VocabSourceResolver.tryRelinkToBook(
        booksDao: db.booksDao,
        readerDao: db.readerDao,
        vocabDao: db.vocabDao,
        vocabId: original.entry.id,
        contextId: original.primaryContext!.id,
        candidateBookId: candidate,
        sentence: original.entry.sentence,
        surface: original.entry.surface,
        lemma: original.entry.lemma,
      );

  Future<void> addParagraphs(int count, {String? last}) async {
    await db.batch((b) {
      b.insertAll(db.paragraphs, [
        for (var i = 1; i <= count; i++)
          ParagraphsCompanion.insert(
            id: 's$i',
            bookId: candidate,
            chapterId: 'new-c',
            index: i,
            content: i == count && last != null
                ? last
                : 'Sentence $i about a bank account.',
          ),
      ]);
    });
  }

  test(
    'finds a unique match after 12,000 paragraphs and reanchors the correct context',
    () async {
      await addEdition(db, candidate, text: 'Another topic.');
      await addParagraphs(
        12171,
        last: 'Overhead. The river bank is green. Why?',
      );
      final res = await relink(await card());
      expect(res.canJump, isTrue);
      expect(res.paragraphId, 's12171');
      final fresh = await card();
      expect(fresh.entry.paragraphId, 's12171');
      expect(fresh.primaryContext!.bookId, candidate);
    },
  );

  test('a second hit beyond the old cap cannot be treated as unique', () async {
    await addEdition(db, candidate);
    await addParagraphs(12005, last: quote);
    expect(await find(), isNull);
    expect((await find(preferred: 's12005'))?.id, 's12005');
    expect((await relink(await card())).canJump, isFalse);
    expect((await card()).entry.bookId, 'original');
  });

  test(
    'preserves negation, word order, numeric values, sign and units',
    () async {
      final falsePositives = [
        ('The river bank is not green.', quote, 'bank'),
        ('The green river is a bank.', quote, 'bank'),
        (
          'A dose of 23.5 mg was significant.',
          'A dose of 25.5 mg was significant.',
          'dose',
        ),
        (
          'The delta was between 5 and 8%.',
          'The delta was between -5 and 8%.',
          'delta',
        ),
        ('The dose was 15 μg per day.', 'The dose was 15 mg per day.', 'dose'),
        ('Was the estimate adjusted?', quote, 'estimate'),
        ('We will arrive at noon.', 'We will arrive at noon.', 'bank'),
      ];
      for (final pair in falsePositives) {
        expect(
          VocabSourceResolver.scoreParagraphMatch(
            paragraphText: pair.$1,
            sentence: pair.$2,
            surface: pair.$3,
            lemma: pair.$3,
          ),
          lessThan(.72),
          reason: pair.$1,
        );
      }
      await addEdition(db, candidate, text: 'The river bank is not green.');
      expect(await find(preferred: 'new-p'), isNull);
      expect(await find(sentence: ''), isNull);
      expect((await find(preferred: 'new-p', sentence: ''))?.id, 'new-p');
    },
  );
  test(
    'ignores a line-wrap hyphen and typographic quotation differences',
    () async {
      await addEdition(
        db,
        candidate,
        text: 'Study. “A signifi-\ncant  3.25% decrease occurred.”',
      );
      expect(
        (await find(
          sentence: '"A significant 3.25% decrease occurred."',
          word: 'significant',
        ))?.id,
        'new-p',
      );
    },
  );
  test(
    'does not relink a stale context after the example was edited',
    () async {
      await addEdition(db, candidate);
      final before = await card();
      await db.vocabDao.updateVocabSentence(
        vocabId: before.entry.id,
        sentence: 'The bank was closed.',
      );
      expect((await relink(before)).canJump, isFalse);
      expect((await card()).primaryContext!.bookId, 'original');
      expect((await card()).entry.sentence, 'The bank was closed.');
    },
  );
  test('a stale deleted context cannot report a successful jump', () async {
    await addEdition(db, candidate);
    final before = await card();
    await db.vocabDao.deleteVocabContext(
      vocabId: before.entry.id,
      contextId: before.primaryContext!.id,
    );
    expect((await relink(before)).canJump, isFalse);
    expect((await card()).contexts, isEmpty);
  });
  test(
    'contextless calls keep the primary and cached source in agreement',
    () async {
      await addEdition(db, candidate);
      final before = await card();
      final result = await VocabSourceResolver.tryRelinkToBook(
        booksDao: db.booksDao,
        readerDao: db.readerDao,
        vocabDao: db.vocabDao,
        vocabId: before.entry.id,
        candidateBookId: candidate,
        sentence: quote,
        surface: 'bank',
        lemma: 'bank',
      );
      expect(result.canJump, isTrue);
      final fresh = await card();
      expect(fresh.entry.bookId, candidate);
      expect(fresh.primaryContext!.bookId, candidate);
      expect(fresh.primaryContext!.paragraphId, fresh.entry.paragraphId);
    },
  );
  test(
    'keyset search visits equal indexes exactly once across batch boundaries',
    () async {
      await addEdition(db, candidate, text: 'Other.');
      await db.batch((b) {
        b.insertAll(db.paragraphs, [
          for (var i = 0; i < 205; i++)
            ParagraphsCompanion.insert(
              id: 'p${i.toString().padLeft(3, '0')}',
              bookId: candidate,
              chapterId: 'new-c',
              index: 4,
              content: i == 204 ? quote : 'The river flows under the bridge.',
            ),
        ]);
      });
      final matches = await db.readerDao
          .sourceCandidates(candidate, 'river')
          .toList();
      expect(matches, hasLength(205));
      expect(matches.map((r) => r.id).toSet(), hasLength(205));
      expect((await find())?.id, 'p204');
    },
  );
}
