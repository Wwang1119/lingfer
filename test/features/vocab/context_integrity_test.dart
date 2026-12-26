import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/vocab_dao.dart';
import 'package:lingfer/features/lexicon/data/lexicon_repository.dart';
import 'package:lingfer/features/vocab/data/vocab_service.dart';

import '../learning_sync/learning_journal_test.dart'
    show addEdition, save, vocabulary, date;

class _Changes implements LearningChanges {
  final words = <String>[];
  bool reject = false;
  @override
  Future<void> wordChanged(String lemma, WordChange change) async {
    if (reject) throw StateError('journal offline');
    words.add('$lemma.${change.name}');
  }

  @override
  Future<void> beforeOpen() async {}
  @override
  Future<void> examplesChanged(String id) async {
    if (reject) throw StateError('journal offline');
  }

  @override
  Future<void> positionChanged(String id) async {}
}

void main() {
  late AppDatabase db;
  late VocabService service;
  late VocabDao dao;
  setUp(() async {
    db = AppDatabase.inMemory();
    dao = db.vocabDao;
    service = vocabulary(db);
    await addEdition(db, 'b');
    await save(db, book: 'b', paragraph: 'b-p');
  });
  tearDown(() => db.close());
  Future<VocabWithSource> card() async =>
      (await dao.getAllVocabWithSource()).single;
  Future<void> edit(
    VocabWithSource item,
    String sentence, {
    bool implicit = false,
  }) => service.editContextAndWord(
    entry: item.entry,
    contextId: implicit ? null : item.primaryContext?.id,
    correctedWord: item.entry.surface,
    sentence: sentence,
    contextSense: item.entry.contextSense,
    lexicon: InMemoryLexiconDataSource(),
  );

  test('an earlier editing sheet cannot overwrite a newer edit', () async {
    final old = await card();
    await edit(old, 'I work at the bank.');
    await expectLater(
      edit(old, 'That bank has closed.'),
      throwsA(isA<VocabEditConflict>()),
    );
    final current = await card();
    expect(current.entry.sentence, 'I work at the bank.');
    expect(current.primaryContext!.sentence, current.entry.sentence);
    expect(current.reviewState, old.reviewState);
  });

  test(
    'implicit primary edits are applied, including intentional short sentences',
    () async {
      final item = await card();
      await edit(item, 'Bank closed.', implicit: true);
      expect((await card()).primaryContext!.sentence, 'Bank closed.');
      expect(await service.repairEmptySentences(), 0);
      expect((await card()).entry.sentence, 'Bank closed.');
    },
  );

  test(
    'background repair skips an already edited sentence in an older review batch',
    () async {
      final item = await card();
      await dao.updateVocabSentence(vocabId: item.entry.id, sentence: '');
      final empty = await card();
      await edit(empty, 'He is the bank manager.');
      expect(await service.repairEmptySentences(batch: [empty]), 0);
      expect((await card()).entry.sentence, 'He is the bank manager.');
    },
  );

  test(
    'an empty sentence never borrows a paragraph from another book',
    () async {
      final item = await card();
      await dao.updateVocabSentence(vocabId: item.entry.id, sentence: '');
      await (db.update(
        db.vocabEntries,
      )).write(const VocabEntriesCompanion(bookId: Value('other')));
      expect(await service.repairEmptySentences(), 0);
      expect((await card()).entry.sentence, isEmpty);
    },
  );

  test(
    'repair fills a verified empty legacy sentence once and preserves review state',
    () async {
      final item = await card();
      await dao.updateVocabSentence(vocabId: item.entry.id, sentence: '');
      expect(await service.repairEmptySentences(), 1);
      final repaired = await card();
      expect(repaired.primaryContext!.sentence, item.entry.sentence);
      expect(repaired.entry.sentence, item.entry.sentence);
      expect(repaired.reviewState, item.reviewState);
      expect(await service.repairEmptySentences(), 0);
    },
  );

  test(
    'missing context mutations never erase an unexpanded legacy sentence',
    () async {
      final item = await card();
      await db.delete(db.vocabContexts).go();
      await expectLater(
        service.deleteSingleContext(vocabId: item.entry.id, contextId: 'stale'),
        throwsA(isA<VocabEditConflict>()),
      );
      await expectLater(
        service.setPrimaryContext(vocabId: item.entry.id, contextId: 'stale'),
        throwsA(isA<VocabEditConflict>()),
      );
      expect((await card()).entry, item.entry);
    },
  );

  test(
    'a later change invalidates an outstanding relink despite identical source text',
    () async {
      final before = await card();
      await addEdition(db, 'fresh');
      await addEdition(db, 'other');
      final target = await db.readerDao.getParagraphById('fresh-p');
      expect(
        await dao.relinkVocabContextSource(
          vocabId: before.entry.id,
          contextId: before.primaryContext!.id,
          bookId: 'other',
          bookTitleSnapshot: 'Other',
          paragraphId: 'other-p',
        ),
        isTrue,
      );
      expect(
        await dao.relinkVocabContextSource(
          vocabId: before.entry.id,
          contextId: before.primaryContext!.id,
          bookId: 'fresh',
          bookTitleSnapshot: 'Fresh',
          paragraphId: 'fresh-p',
          expected: before,
          verifiedParagraph: target,
        ),
        isFalse,
      );
      expect((await card()).entry.bookId, 'other');
    },
  );

  test(
    'a changed paragraph cannot receive the link from an earlier search',
    () async {
      final before = await card();
      await addEdition(db, 'new');
      final para = await db.readerDao.getParagraphById('new-p');
      await (db.update(db.paragraphs)..where((p) => p.id.equals('new-p')))
          .write(const ParagraphsCompanion(content: Value('Nothing here.')));
      expect(
        await dao.relinkVocabContextSource(
          vocabId: before.entry.id,
          contextId: before.primaryContext!.id,
          bookId: 'new',
          bookTitleSnapshot: 'New',
          paragraphId: 'new-p',
          expected: before,
          verifiedParagraph: para,
        ),
        isFalse,
      );
      expect((await card()).entry, before.entry);
    },
  );

  test(
    'the history reset touches only changed counters and journals relevant local words atomically',
    () async {
      await dao.markWordKnown('manual', date);
      for (final lemma in ['bank', 'manual', 'onlylooked']) {
        await dao.upsertActiveLookupProfile(lemma: lemma, now: date);
        await dao.upsertActiveLookupProfile(
          lemma: lemma,
          now: date.add(const Duration(days: 1)),
        );
      }
      await dao.upsertActiveLookupProfile(
        lemma: 'autre',
        language: 'fr',
        now: date,
      );
      await dao.upsertActiveLookupProfile(
        lemma: 'bank',
        profileId: 'other',
        now: date,
      );
      final french = await dao.getVocabProfile('autre', language: 'fr');
      final other = await dao.getVocabProfile('bank', profileId: 'other');
      expect(french!.recentLookupDays, isNotEmpty);
      expect(other!.recentLookupDays, isNotEmpty);
      final before = await card();
      final changes = _Changes()..reject = true;
      db.learningChanges = changes;
      await expectLater(service.resetPersonalizationStats(), throwsStateError);
      expect((await card()).profile, before.profile);
      changes.reject = false;
      expect(await service.resetPersonalizationStats(), 3);
      expect(await dao.getVocabProfile('autre', language: 'fr'), french);
      expect(await dao.getVocabProfile('bank', profileId: 'other'), other);
      expect(changes.words, unorderedEquals(['bank.reset', 'manual.reset']));
      final updated = await card();
      expect(updated.profile!.recentLookupDays, isEmpty);
      expect(updated.profile!.revision, before.profile!.revision + 1);
      expect(updated.entry, before.entry);
      expect(updated.reviewState, before.reviewState);
      expect(updated.contexts, before.contexts);
      expect(await dao.getKnownLemmas(), {'manual'});
      expect(await service.resetPersonalizationStats(), 0);
      expect(changes.words, hasLength(2));
    },
  );
  test(
    'a second example retains its lemma and attribution during sentence-only editing',
    () async {
      await service.saveWordToVocab(
        lemma: 'bank',
        surface: 'banks',
        sentence: 'Both banks declined.',
        bookId: 'other',
        paragraphId: 'p',
        dictSense: '银行',
        contextSense: '银行',
        senseSource: 'ai',
        allowAdditionalContext: true,
      );
      final before = await card();
      final other = before.contexts.firstWhere((e) => !e.isPrimary);
      await service.editContextAndWord(
        entry: before.entry,
        contextId: other.id,
        expectedContext: other,
        correctedWord: other.surface,
        sentence: 'Both banks declined credit.',
        contextSense: other.contextSense,
        lexicon: InMemoryLexiconDataSource(),
      );
      final after = await card();
      expect(after.entry, before.entry);
      final saved = after.contexts.firstWhere((e) => e.id == other.id);
      expect(saved.surface, 'banks');
      expect(saved.senseSource, 'ai');
      expect(saved.sentence, 'Both banks declined credit.');
      await expectLater(
        service.deleteSingleContext(
          vocabId: before.entry.id,
          contextId: other.id,
          expected: other,
        ),
        throwsA(isA<VocabEditConflict>()),
      );
      await expectLater(
        service.setPrimaryContext(
          vocabId: before.entry.id,
          contextId: other.id,
          expected: other,
        ),
        throwsA(isA<VocabEditConflict>()),
      );
      expect((await card()).contexts, after.contexts);
    },
  );
  test(
    'renaming into a lookup-only spelling combines distinct days and keeps the schedule',
    () async {
      await dao.upsertActiveLookupProfile(lemma: 'bank', now: date);
      for (var day = 1; day <= 15; day++) {
        await dao.upsertActiveLookupProfile(
          lemma: 'banks',
          now: date.subtract(Duration(days: day)),
        );
      }
      final prior = (await dao.getVocabProfile('banks'))!;
      final item = await card();
      expect(
        await service.replaceVocabWord(
          oldEntry: item.entry,
          correctedWord: 'banks',
          lexicon: InMemoryLexiconDataSource(),
        ),
        isTrue,
      );
      final after = await card();
      expect(after.entry.id, item.entry.id);
      expect(after.reviewState, item.reviewState);
      expect(after.profile!.recentLookupDays.split(','), hasLength(14));
      expect(after.profile!.lastLookupDay, '2026-12-22');
      expect(after.profile!.revision, prior.revision + 1);
      expect(await dao.getVocabProfile('bank'), isNull);
    },
  );
  test(
    'a large history reset updates every changed row in a single operation',
    () async {
      await db.batch((batch) {
        batch.insertAll(db.vocabProfiles, [
          for (var i = 0; i < 5000; i++)
            VocabProfilesCompanion.insert(
              lemma: 'word$i',
              recentLookupDays: const Value('2026-12-22'),
              lastLookupDay: const Value('2026-12-22'),
              recentFirstAttemptLapses: const Value(1),
            ),
        ]);
      });
      expect(await service.resetPersonalizationStats(), 5000);
      expect(await service.resetPersonalizationStats(), 0);
      expect(
        (await dao.getVocabProfile('word4999'))!.recentFirstAttemptLapses,
        0,
      );
      expect((await card()).entry.lemma, 'bank');
    },
  );
}
