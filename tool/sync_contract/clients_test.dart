import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/vocab_dao.dart';
import 'package:lingfer/features/auth/domain/auth_models.dart';
import 'package:lingfer/features/learning_sync/data/learning_journal.dart';
import 'package:lingfer/features/learning_sync/data/sync_api.dart';
import 'package:lingfer/features/learning_sync/data/sync_engine.dart';
import 'package:lingfer/features/learning_sync/domain/sync_models.dart';
import 'package:lingfer/features/vocab/data/vocab_service.dart';

import '../../test/features/learning_sync/learning_journal_test.dart'
    show addEdition;

class _Client {
  _Client(this.root, this.name, this.origin, this.identity) {
    open();
  }
  final Directory root;
  final String name;
  final String origin;
  final StoredAuthSnapshot identity;
  late AppDatabase db;
  late LearningJournal journal;
  late SyncEngine engine;
  late SyncApi api;
  late VocabService service;
  String get session => identity.session.sessionId;

  void open() {
    db = AppDatabase(NativeDatabase(File('${root.path}/$name.sqlite')));
    journal = LearningJournal(
      db,
      profileDigest(origin, identity.user.id),
      dictionary: (word) => word == 'bank' ? '银行' : '',
    );
    api = SyncApi(
      baseUrl: origin,
      owner: identity.user.id,
      sessionId: session,
      session: (_) async => identity,
    );
    engine = SyncEngine(journal: journal, remote: api, sessionId: session);
    service = VocabService(
      vocabDao: db.vocabDao,
      aiClient: AiClient(vocabDao: db.vocabDao, proxyUrl: '', appSecret: ''),
    );
  }

  Future<String> enable([SyncOptions options = const SyncOptions()]) async {
    final current = await api.status();
    final grant = await api.enable(current.generation, options);
    final generation = grant.generation!;
    await journal.configure(
      generation: generation,
      session: session,
      options: options,
    );
    return generation;
  }

  Future<VocabWithSource> card() async =>
      (await db.vocabDao.getVocabWithSourceByLemma('bank'))!;
  Future<void> dispose() async {
    engine.close();
    await db.close();
  }
}

void main() {
  test(
    'two devices, offline retry, same-round conflict, private scopes and cloud erasure',
    () async {
      // This test deliberately holds independent SQLite files and executors.
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      final fixture = File(Platform.environment['LINGFER_LOCAL_FIXTURE']!);
      final settings = jsonDecode(await fixture.readAsString()) as SyncMap;
      final origin = 'http://127.0.0.1:${settings['port'] as int}';
      _Client device(int i) {
        final client = _Client(
          fixture.parent,
          'device-$i',
          origin,
          StoredAuthSnapshot.fromJson(
            (settings['accounts'] as List)[i] as SyncMap,
          ),
        );
        addTearDown(client.dispose);
        return client;
      }

      final a = device(0), b = device(1), other = device(2), later = device(3);
      final epoch = await a.enable();
      expect(await b.enable(), epoch);
      expect(await other.enable(), isNot(epoch));
      final now = DateTime(2026, 12, 15, 10);
      await addEdition(a.db, 'original', page: 2);
      await a.service.saveWordToVocab(
        lemma: 'bank',
        surface: 'bank',
        sentence: 'The river bank is green.',
        bookId: 'original',
        paragraphId: 'original-p',
        dictSense: '银行',
        contextSense: '河岸',
        senseSource: 'user',
        now: now,
      );
      expect((await a.journal.summary()).pending, 1);

      // Simulate a lost reply after the service committed, followed by device restart.
      final batch = await a.journal.nextBatch(epoch);
      await a.api.push(epoch, batch);
      await a.dispose();
      a.open();
      expect((await a.journal.nextBatch(epoch)).single.id, batch.single.id);
      final first = a.engine.run();
      expect(identical(first, a.engine.run()), isTrue);
      expect((await first).pending, 0);
      await b.engine.run();
      final card = await b.card();
      expect(card.entry.dictSense, '银行');
      expect(card.entry.sentence, isEmpty);
      expect(card.entry.contextSense, isEmpty);
      expect(card.entry.id, isNot((await a.card()).entry.id));
      await other.engine.run();
      expect(await other.db.vocabDao.getVocabByLemma('bank'), isNull);

      await b.service.submitReviewGrade(item: card, grade: 4, now: now);
      await b.engine.run();
      await a.engine.run();
      expect(
        (await a.card()).reviewState!.dueAt,
        (await b.card()).reviewState!.dueAt,
      );
      expect((await a.card()).reviewState!.repetitions, 1);

      // Two independent answers for the same server revision.
      final next = now.add(const Duration(days: 1));
      await a.service.submitReviewGrade(
        item: await a.card(),
        grade: 4,
        now: next,
      );
      // B also looked up the word offline. Merging that observation after A's
      // answer must not let B's stale grade override the new schedule.
      await b.service.recordActiveWordLookup(lemma: 'bank', now: next);
      await b.service.submitReviewGrade(
        item: await b.card(),
        grade: 1,
        now: next,
      );
      await a.engine.run();
      expect((await b.engine.run()).conflicts, 1);
      final conflict = (await b.journal.conflicts()).single;
      expect(conflict.review, isTrue);
      await expectLater(
        b.journal.resolve(conflict, keepLocal: true),
        throwsA(isA<SyncFailure>()),
      );
      await b.journal.resolve(conflict, keepLocal: false);
      expect((await b.card()).reviewState!.repetitions, 2);
      expect((await b.engine.run()).pending, 0);

      const expanded = SyncOptions(examples: true, positions: true);
      await a.enable(expanded);
      await a.db.booksDao.updateReadingProgress(
        bookId: 'original',
        paragraphId: 'original-p',
        progressPercent: .5,
        openedAt: now,
        textOffset: 3,
        pdfPage: 2,
        pdfFraction: .48,
      );
      await a.engine.run();
      await b.engine.run();
      expect((await b.card()).entry.sentence, isEmpty);
      expect((await b.journal.conflicts()), isEmpty);
      await b.enable(expanded);
      await b.engine.run();
      expect((await b.card()).entry.contextSense, '河岸');
      final suggestion = (await b.journal.conflicts()).single;
      expect(suggestion.kind, 'position');
      expect(await b.journal.matchPosition(suggestion.remote!), isNull);
      await addEdition(b.db, 'different-name', page: 2);
      await b.journal.resolve(suggestion, keepLocal: false);
      expect(
        (await b.db.booksDao.getBookById(
          'different-name',
        ))!.progressPdfFraction,
        .48,
      );
      await b.db.booksDao.deleteBookCascade('different-name');
      expect((await b.card()).entry.contextSense, '河岸');
      await a.service.recordActiveWordLookup(lemma: 'bank', now: now);
      await a.engine.run();
      await later.enable(expanded);
      await later.engine.run();
      expect((await later.card()).entry.contextSense, '河岸');
      expect((await later.card()).reviewState!.repetitions, 2);
      expect(
        (await later.card()).profile!.recentLookupDays,
        '2026-12-15,2026-12-16',
      );

      // Removing a mastered card keeps its known marker. A replica with
      // saved text must explicitly accept the removal or restore that text.
      await a.service.markWordKnownOrMastered('bank');
      await a.engine.run();
      await a.service.deleteSavedCard(await a.card());
      await a.engine.run();
      expect(await a.db.vocabDao.getVocabByLemma('bank'), isNull);
      expect(await a.db.vocabDao.getKnownLemmas(), contains('bank'));
      await later.engine.run();
      final remove = (await later.journal.conflicts()).singleWhere(
        (c) => c.kind == 'word',
      );
      expect(remove.removesCard, isTrue);
      expect((await later.card()).entry.contextSense, '河岸');
      await later.journal.resolve(remove, keepLocal: false);
      expect(await later.db.vocabDao.getVocabByLemma('bank'), isNull);
      expect(await later.db.vocabDao.getKnownLemmas(), contains('bank'));
      expect(
        (await later.journal.conflicts()).where((c) => c.kind == 'example'),
        isEmpty,
      );

      await b.engine.run();
      final cardChoice = (await b.journal.conflicts()).singleWhere(
        (c) => c.kind == 'word',
      );
      expect((await b.card()).entry.contextSense, '河岸');
      await b.journal.resolve(cardChoice, keepLocal: true);
      final sentenceChoice = (await b.journal.conflicts()).singleWhere(
        (c) => c.kind == 'example',
      );
      expect(
        await b.journal.localExample(sentenceChoice),
        (await b.card()).entry.sentence,
      );
      await b.journal.resolve(sentenceChoice, keepLocal: true);
      expect((await b.engine.run()).pending, 0);
      await a.engine.run();
      expect((await a.card()).entry.contextSense, '河岸');
      expect((await a.card()).reviewState!.repetitions, 2);

      await b.api.disable();
      await expectLater(b.engine.run(), throwsA(isA<SyncFailure>()));
      await b.enable(expanded);
      await b.service.markWordKnownOrMastered('bank');
      await a.api.erase(epoch);
      await expectLater(
        b.engine.run(),
        throwsA(
          isA<SyncFailure>().having(
            (e) => e.code,
            'reason',
            'generation_changed',
          ),
        ),
      );
      expect((await b.journal.summary()).pending, greaterThan(0));
      expect((await b.card()).isMastered, isTrue);
      expect((await other.engine.run()).pending, 0);
    },
  );
}
