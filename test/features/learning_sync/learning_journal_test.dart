import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/features/learning_sync/data/learning_journal.dart';
import 'package:lingfer/features/learning_sync/domain/sync_models.dart';
import 'package:lingfer/features/vocab/data/vocab_service.dart';

const epoch = '0123456789abcdef0123456789abcdef';
const session = 'local-session';
final owner = profileDigest('local', 'reader');
final date = DateTime(2026, 12, 22, 10);

VocabService vocabulary(AppDatabase db) => VocabService(
  vocabDao: db.vocabDao,
  aiClient: AiClient(vocabDao: db.vocabDao, proxyUrl: '', appSecret: ''),
);

Future<void> save(
  AppDatabase db, {
  String lemma = 'bank',
  String book = 'original',
  String paragraph = 'p',
}) async {
  await vocabulary(db).saveWordToVocab(
    lemma: lemma,
    surface: lemma,
    sentence: 'The river bank is green.',
    bookId: book,
    paragraphId: paragraph,
    dictSense: '河岸',
    contextSense: '用户的句中义',
    senseSource: 'user',
    now: date,
  );
}

Future<void> addEdition(
  AppDatabase db,
  String id, {
  String? digest,
  String text = 'The river bank is green.',
  int? page,
}) async {
  await db.booksDao.insertBookWithContent(
    book: BooksCompanion.insert(
      id: id,
      title: '绝密书名',
      author: '作者',
      sourceType: page == null ? 'txt' : 'pdf',
      filePath: '/private/$id.txt',
      addedAt: date,
      contentHash: Value(digest ?? syncDigest('file-contents')),
    ),
    chapterEntries: [
      ChaptersCompanion.insert(
        id: '$id-c',
        bookId: id,
        index: 0,
        title: '原文标题',
      ),
    ],
    paragraphEntries: [
      ParagraphsCompanion.insert(
        id: '$id-p',
        bookId: id,
        chapterId: '$id-c',
        index: 0,
        content: text,
        sourcePdfPage: Value(page),
      ),
    ],
  );
}

SyncSnapshot snapshot(SyncOperation op, int revision, int sequence) =>
    SyncSnapshot.parse({
      'kind': op.kind,
      'key': op.key,
      'revision': revision,
      'sequence': sequence,
      'last_action': op.action,
      'payload': op.payload,
    });
Future<void> ack(
  LearningJournal journal,
  SyncOperation op,
  int revision,
  int sequence,
) => journal.acknowledge(epoch, [
  SyncAck(op, 'applied', revision, sequence, null),
]);

void main() {
  late AppDatabase db;
  late LearningJournal journal;
  setUp(() {
    // Each simulated device has a separate database and executor.
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = AppDatabase.inMemory();
    journal = LearningJournal(
      db,
      owner,
      dictionary: (word) => word == 'bank' ? '银行' : '',
    );
  });
  tearDown(() => db.close());

  test(
    'guest tables remain untouched and an initial copy does not send anything before consent',
    () async {
      final guest = AppDatabase.inMemory();
      addTearDown(guest.close);
      await save(guest);
      expect(
        await guest
            .customSelect(
              "SELECT name FROM sqlite_master WHERE name LIKE 'learning_%'",
            )
            .get(),
        isEmpty,
      );
      await save(db);
      expect((await journal.summary()).enabled, isFalse);
      expect((await journal.summary()).pending, 0);
      final counts = await LearningJournal.counts(db);
      expect(counts.words, 1);
      expect(counts.examples, 1);
      await journal.configure(
        generation: epoch,
        session: session,
        options: const SyncOptions(),
      );
      expect(await journal.captureBatch(), 1);
      expect(await journal.captureBatch(), 0);
      await vocabulary(
        db,
      ).recordActiveWordLookup(lemma: 'other', surface: 'Other');
      final single = (await journal.nextBatch(epoch)).single;
      expect(single.kind, 'word');
      expect(single.key, 'en:bank');
      final body = jsonEncode(single.toJson());
      for (final private in [
        'The river',
        '用户的句中义',
        'original',
        '河岸',
        'other',
        'private',
        'session',
      ]) {
        expect(body, isNot(contains(private)));
      }
    },
  );

  test(
    'rollback is atomic, a sealed operation survives disk restart, review rounds retain order',
    () async {
      final tmp = Directory.systemTemp.createTempSync('learning_local_');
      addTearDown(() => tmp.delete(recursive: true));
      final file = File('${tmp.path}/local.db');
      AppDatabase open() => AppDatabase(NativeDatabase(file));
      var disk = open();
      var log = LearningJournal(disk, owner);
      await log.configure(
        generation: epoch,
        session: session,
        options: const SyncOptions(),
      );
      await disk.customStatement(
        """CREATE TRIGGER block_sync BEFORE INSERT ON learning_pending BEGIN
      SELECT RAISE(ABORT,'full'); END""",
      );
      await expectLater(save(disk), throwsA(anything));
      expect(await disk.vocabDao.getVocabByLemma('bank'), isNull);
      expect((await log.summary()).pending, 0);
      await disk.customStatement('DROP TRIGGER block_sync');
      await save(disk);
      final first = (await log.nextBatch(epoch)).single;
      for (final delta in [0, 1]) {
        final item = (await disk.vocabDao.getVocabWithSourceByLemma('bank'))!;
        await vocabulary(disk).submitReviewGrade(
          item: item,
          grade: 4,
          now: date.add(Duration(days: delta)),
        );
      }
      expect((await log.summary()).pending, 3);
      await disk.close();
      disk = open();
      log = LearningJournal(disk, owner);
      final replay = (await log.nextBatch(epoch)).single;
      expect(replay.toJson(), first.toJson());
      await ack(log, replay, 1, 1);
      for (final i in [1, 2]) {
        final review = (await log.nextBatch(epoch)).single;
        expect(review.action, 'review');
        expect(review.base, i);
        expect((review.payload!['review'] as SyncMap)['repetitions'], i);
        await ack(log, review, i + 1, i + 1);
      }
      expect((await log.summary()).pending, 0);
      await disk.close();
      final mismatch = open();
      final wrong = LearningJournal(mismatch, profileDigest('local', 'wrong'));
      await expectLater(wrong.summary(), throwsA(anything));
      await mismatch.close();
    },
  );

  test(
    'same edition renamed, incorrect edition and correct PDF page all require an explicit choice',
    () async {
      const options = SyncOptions(positions: true);
      await journal.configure(
        generation: epoch,
        session: session,
        options: options,
      );
      await addEdition(db, 'local', page: 2);
      for (final fraction in [0.1, 0.35, 0.62]) {
        await db.booksDao.updateReadingProgress(
          bookId: 'local',
          paragraphId: 'local-p',
          progressPercent: .5,
          openedAt: date,
          textOffset: 4,
          pdfPage: 2,
          pdfFraction: fraction,
        );
      }
      final op = (await journal.nextBatch(epoch)).single;
      expect(op.kind, 'position');
      expect(op.payload!['fraction'], .62);
      final json = jsonEncode(op.toJson());
      for (final text in [
        '绝密书名',
        '/private/',
        'The river bank',
        '原文标题',
        'local-p',
      ]) {
        expect(json, isNot(contains(text)));
      }
      final remote = AppDatabase.inMemory();
      addTearDown(remote.close);
      final other = LearningJournal(remote, owner);
      await other.configure(
        generation: epoch,
        session: 'other',
        options: options,
      );
      await addEdition(
        remote,
        'same-title',
        digest: syncDigest('another edition'),
        page: 2,
      );
      final changed = snapshot(op, 1, 1);
      await other.applyPage(epoch, '', (
        cursor: '$epoch.1',
        more: false,
        changes: [changed],
      ));
      expect(await other.matchPosition(changed), isNull);
      final conflict = (await other.conflicts()).single;
      await expectLater(
        other.resolve(conflict, keepLocal: false),
        throwsA(isA<SyncFailure>()),
      );
      await addEdition(remote, 'renamed', page: 2);
      expect((await other.matchPosition(changed))?.book.id, 'renamed');
      expect(
        (await remote.booksDao.getBookById('renamed'))!.progressPdfPage,
        isNull,
      );
      await other.resolve(conflict, keepLocal: false);
      final accepted = (await remote.booksDao.getBookById('renamed'))!;
      expect(accepted.progressPdfPage, 2);
      expect(accepted.progressPdfFraction, .62);
      expect(accepted.progressOffset, 4);
      expect((await other.summary()).pending, 0);
      await remote.booksDao.deleteBookCascade('renamed');
      expect((await other.summary()).pending, 0);
      await addEdition(remote, 'changed', text: 'parser changed', page: 2);
      expect(await other.matchPosition(changed), isNull);
    },
  );

  for (final status in ['applied', 'unchanged']) {
    test(
      'a stale $status lookup cannot authorize an offline review over another answer',
      () async {
        await journal.configure(
          generation: epoch,
          session: session,
          options: const SyncOptions(),
        );
        await save(db);
        final first = (await journal.nextBatch(epoch)).single;
        await ack(journal, first, 1, 1);
        await vocabulary(db).recordActiveWordLookup(
          lemma: 'bank',
          now: date.add(const Duration(days: 1)),
        );
        final lookup = (await journal.nextBatch(epoch)).single;
        expect(lookup.action, 'observe');
        final item = (await db.vocabDao.getVocabWithSourceByLemma('bank'))!;
        await vocabulary(db).submitReviewGrade(
          item: item,
          grade: 4,
          now: date.add(const Duration(days: 1)),
        );
        final revision = status == 'applied' ? 3 : 2;
        await journal.acknowledge(epoch, [
          SyncAck(lookup, status, revision, revision, null),
        ]);
        final review = (await journal.nextBatch(epoch)).single;
        expect(review.action, 'review');
        expect(review.base, 1);
        await journal.acknowledge(epoch, [
          SyncAck(
            review,
            'conflict',
            revision,
            revision,
            snapshot(first, revision, revision),
          ),
        ]);
        expect((await journal.conflicts()).single.review, isTrue);
        expect((await journal.summary()).pending, 1);
        expect(await journal.nextBatch(epoch), isEmpty);
      },
    );
  }

  test('an early quote edit waits for its unseeded parent', () async {
    await save(db);
    final entry = (await db.vocabDao.getVocabByLemma('bank'))!;
    await journal.configure(
      generation: epoch,
      session: session,
      options: const SyncOptions(examples: true),
    );
    await db.vocabDao.updateContextSense(
      vocabId: entry.id,
      contextSense: '河岸，靠水的一边',
      senseSource: 'user',
    );
    expect(await journal.nextBatch(epoch), isEmpty);
    expect(await journal.captureBatch(limit: 1), 1);
    final word = (await journal.nextBatch(epoch)).single;
    expect(word.kind, 'word');
    await ack(journal, word, 1, 1);
    await journal.captureBatch();
    final example = (await journal.nextBatch(epoch)).single;
    expect(example.kind, 'example');
    expect(example.payload!['sense'], '河岸，靠水的一边');
    await ack(journal, example, 1, 2);
    expect((await journal.summary()).pending, 0);
  });

  test(
    'deferred examples and cursor commit together and a failed page can be replayed',
    () async {
      const options = SyncOptions(examples: true);
      await journal.configure(
        generation: epoch,
        session: session,
        options: options,
      );
      await save(db);
      final first = (await journal.nextBatch(epoch)).single;
      await ack(journal, first, 1, 1);
      final quote = (await journal.nextBatch(epoch)).single;
      expect(quote.kind, 'example');
      final remote = AppDatabase.inMemory();
      addTearDown(remote.close);
      final log = LearningJournal(remote, owner, dictionary: (_) => '词典义');
      await log.configure(
        generation: epoch,
        session: 'other',
        options: options,
      );
      await log.applyPage(epoch, '', (
        cursor: '$epoch.2',
        more: true,
        changes: [snapshot(quote, 1, 2)],
      ));
      expect((await log.summary()).cursor, '$epoch.2');
      final tail = (
        cursor: '$epoch.3',
        more: false,
        changes: [snapshot(first, 2, 3)],
      );
      await remote.customStatement(
        """CREATE TRIGGER block_example BEFORE INSERT ON vocab_contexts BEGIN
      SELECT RAISE(ABORT,'interrupted'); END""",
      );
      await expectLater(
        log.applyPage(epoch, '$epoch.2', tail),
        throwsA(anything),
      );
      expect((await log.summary()).cursor, '$epoch.2');
      expect(await remote.vocabDao.getVocabByLemma('bank'), isNull);
      await remote.customStatement('DROP TRIGGER block_example');
      await log.applyPage(epoch, '$epoch.2', tail);
      final card = (await remote.vocabDao.getVocabWithSourceByLemma('bank'))!;
      expect(card.contexts.single.sentence, 'The river bank is green.');
      expect(card.entry.dictSense, '词典义');
      expect(card.entry.contextSense, '用户的句中义');
      expect((await log.summary()).pending, 0);
      expect((await log.summary()).cursor, '$epoch.3');
    },
  );

  test(
    'withdrawn scopes hold queued examples and an old generation cannot resume silently',
    () async {
      await journal.configure(
        generation: epoch,
        session: session,
        options: const SyncOptions(examples: true),
      );
      await save(db);
      await journal.pause();
      expect(await journal.matchesSession(session), isFalse);
      await expectLater(journal.nextBatch(epoch), throwsA(isA<SyncFailure>()));
      await journal.configure(
        generation: epoch,
        session: 'new-session',
        options: const SyncOptions(),
      );
      final first = (await journal.nextBatch(epoch)).single;
      await ack(journal, first, 1, 1);
      expect(await journal.nextBatch(epoch), isEmpty);
      expect((await journal.summary()).held, 1);
      const next = 32;
      await expectLater(
        journal.configure(
          generation: 'a' * next,
          session: session,
          options: const SyncOptions(),
        ),
        throwsA(isA<SyncFailure>()),
      );
      expect(await journal.exportPending(), contains('用户的句中义'));
      expect(await journal.exportPending(), isNot(contains('new-session')));
    },
  );
}
