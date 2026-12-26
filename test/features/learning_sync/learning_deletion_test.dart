import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/vocab_dao.dart';
import 'package:lingfer/features/learning_sync/data/learning_journal.dart';
import 'package:lingfer/features/learning_sync/domain/sync_models.dart';

import 'learning_journal_test.dart'
    show epoch, session, owner, ack, save, vocabulary;

void main() {
  late AppDatabase db;
  late LearningJournal journal;
  late SyncOperation word;
  late SyncOperation example;
  setUp(() async {
    db = AppDatabase.inMemory();
    journal = LearningJournal(db, owner);
    await journal.configure(
      generation: epoch,
      session: session,
      options: const SyncOptions(examples: true),
    );
    await save(db);
    word = (await journal.nextBatch(epoch)).single;
    await ack(journal, word, 1, 1);
    example = (await journal.nextBatch(epoch)).single;
    await ack(journal, example, 1, 2);
  });
  tearDown(() async {
    await db.close();
  });

  Future<void> receiveDeletes({bool known = false}) async {
    final snapshot = SyncSnapshot(
      kind: 'word',
      key: word.key,
      revision: 2,
      sequence: 3,
      action: known ? 'put' : 'delete',
      payload: known
          ? {...word.payload!, 'state': 'known', 'review': null}
          : null,
    );
    await journal.applyPage(epoch, '', (
      changes: [snapshot],
      cursor: 'first',
      more: true,
    ));
    await journal.applyPage(epoch, 'first', (
      changes: [
        SyncSnapshot(
          kind: 'example',
          key: example.key,
          revision: 2,
          sequence: 4,
          action: 'delete',
          payload: null,
        ),
      ],
      cursor: 'last',
      more: false,
    ));
  }

  test(
    'a held parent protects the attached example across page boundaries',
    () async {
      await receiveDeletes();
      final decision = (await journal.conflicts()).single;
      expect(decision.kind, 'word');
      expect(decision.removesCard, isTrue);
      expect(
        (await db.vocabDao.getAllVocabWithSource()).single.contexts,
        hasLength(1),
      );
      await journal.resolve(decision, keepLocal: true);
      final restore = (await journal.nextBatch(epoch)).single;
      expect(restore.action, 'resolve');
      expect(restore.base, 2);
      expect(restore.kind, 'word');
      await ack(journal, restore, 3, 5);
      final child = (await journal.conflicts()).single;
      expect(child.kind, 'example');
      expect(await journal.localExample(child), example.payload!['sentence']);
      await journal.resolve(child, keepLocal: true);
      final retry = (await journal.nextBatch(epoch)).single;
      expect(retry.kind, 'example');
      expect(retry.base, 2);
      expect(retry.action, 'resolve');
      expect(retry.payload, example.payload);
    },
  );

  test(
    'a confirmed removal forgets the quote as well as its sync cache',
    () async {
      await receiveDeletes(known: true);
      await journal.resolve(
        (await journal.conflicts()).single,
        keepLocal: false,
      );
      expect(await db.vocabDao.getKnownLemmas(), {'bank'});
      expect(await db.vocabDao.getAllVocabWithSource(), isEmpty);
      expect(await db.select(db.vocabContexts).get(), isEmpty);
      expect(await journal.conflicts(), isEmpty);
      expect((await journal.summary()).pending, 0);
      final rows = await db
          .customSelect('SELECT payload FROM learning_versions')
          .get();
      expect(
        jsonEncode(rows.map((r) => r.data).toList()),
        isNot(contains('river bank')),
      );
    },
  );

  test(
    'edits while a removal prompt is open demand a fresh decision',
    () async {
      await receiveDeletes();
      final stale = (await journal.conflicts()).single;
      final original = (await db.vocabDao.getAllVocabWithSource()).single;
      await db.vocabDao.updateVocabContextAndWord(
        surface: original.entry.surface,
        sentence: original.entry.sentence,
        vocabId: original.entry.id,
        contextId: original.contexts.single.id,
        contextSense: '更新后的解释',
        senseSource: 'user',
      );
      await expectLater(
        journal.resolve(stale, keepLocal: false),
        throwsA(isA<SyncFailure>()),
      );
      expect(
        (await db.vocabDao.getAllVocabWithSource()).single.entry.contextSense,
        '更新后的解释',
      );
      final current = (await journal.conflicts()).single;
      await journal.resolve(current, keepLocal: false);
      expect(await db.vocabDao.getAllVocabWithSource(), isEmpty);
      expect((await journal.summary()).pending, 0);
    },
  );

  test('a concurrent deletion differs from duplicate review grading', () async {
    final card = (await db.vocabDao.getAllVocabWithSource()).single;
    await vocabulary(db).submitReviewGrade(item: card, grade: 4);
    await receiveDeletes();
    final choice = (await journal.conflicts()).single;
    expect(choice.removesCard, isTrue);
    expect(choice.review, isFalse);
    await journal.resolve(choice, keepLocal: true);
    final retry = (await journal.nextBatch(epoch)).single;
    expect(retry.action, 'resolve');
    expect((retry.payload!['review'] as SyncMap)['repetitions'], 1);
  });
}
