import 'dart:io';

import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/tables.dart';
import 'package:lingfer/core/db/vocab_dao.dart';
import 'package:lingfer/features/lexicon/data/lexicon_repository.dart';
import 'package:lingfer/features/lexicon/domain/gloss_selector.dart';
import 'package:lingfer/features/lexicon/domain/lexicon_models.dart';
import 'package:lingfer/features/settings/data/reading_prefs.dart';
import 'package:lingfer/features/vocab/data/vocab_service.dart';
import 'package:lingfer/features/vocab/domain/vocab_profile_explainer.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as raw_sql;

LexiconDataSource buildL2TestLexicon() => InMemoryLexiconDataSource(
      stopwords: const <String>{'the', 'was', 'and', 'in'},
      entries: const <String, LexiconEntry>{
        'significant': LexiconEntry(
          word: 'significant',
          phonetic: 'sɪɡˈnɪfɪkənt',
          level: 3, // CET-4
          frq: 719,
          shortZh: '显著的',
          fullZh: 'adj. 显著的；重要的',
        ),
        'ubiquitous': LexiconEntry(
          word: 'ubiquitous',
          phonetic: 'juːˈbɪkwɪtəs',
          level: 7,
          frq: 8148,
          shortZh: '无所不在的',
          fullZh: 'adj. 无所不在的',
        ),
        'cohort': LexiconEntry(
          word: 'cohort',
          phonetic: 'ˈkəʊhɔːt',
          level: 6,
          frq: 6100,
          shortZh: '队列',
          fullZh: 'n. 受试队列；群体',
        ),
      },
    );

void main() {
  test(
    'L2 backup copy + transactional v4 -> v5 migration preserves counts, sources, review progress, legacy_vocab_id mapping, and marks ambiguous legacy provenance unknown',
    () async {
      final dir = Directory.systemTemp.createTempSync('lingfer_mig_v4_v5_');
      final dbFile = File(p.join(dir.path, 'lingfer_v2.sqlite'));
      addTearDown(() {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });

      final raw = raw_sql.sqlite3.open(dbFile.path);
      raw.execute('''
        CREATE TABLE books (id TEXT NOT NULL PRIMARY KEY, title TEXT NOT NULL, author TEXT NOT NULL, source_type TEXT NOT NULL, file_path TEXT NOT NULL, cover_path TEXT, added_at INTEGER NOT NULL, last_opened_at INTEGER, progress_paragraph_id TEXT, progress_percent REAL NOT NULL DEFAULT 0.0, content_hash TEXT, reading_mode TEXT, show_inline_zh INTEGER);
        CREATE TABLE chapters (id TEXT NOT NULL PRIMARY KEY, book_id TEXT NOT NULL, "index" INTEGER NOT NULL, title TEXT NOT NULL);
        CREATE TABLE paragraphs (id TEXT NOT NULL PRIMARY KEY, book_id TEXT NOT NULL, chapter_id TEXT NOT NULL, "index" INTEGER NOT NULL, text TEXT NOT NULL);
        CREATE TABLE known_words (lemma TEXT NOT NULL PRIMARY KEY, marked_at INTEGER NOT NULL);
        CREATE TABLE vocab_entries (id TEXT NOT NULL PRIMARY KEY, lemma TEXT NOT NULL, surface TEXT NOT NULL, sentence TEXT NOT NULL, book_id TEXT NOT NULL, paragraph_id TEXT NOT NULL, dict_sense TEXT NOT NULL, context_sense TEXT NOT NULL, sense_source TEXT NOT NULL DEFAULT 'none', created_at INTEGER NOT NULL, status TEXT NOT NULL DEFAULT 'learning', mastered_at INTEGER);
        CREATE TABLE vocab_contexts (id TEXT NOT NULL PRIMARY KEY, vocab_id TEXT NOT NULL, surface TEXT NOT NULL, sentence TEXT NOT NULL, book_id TEXT NOT NULL, book_title_snapshot TEXT NOT NULL DEFAULT '', paragraph_id TEXT NOT NULL, context_sense TEXT NOT NULL, sense_source TEXT NOT NULL DEFAULT 'none', is_primary INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL);
        CREATE TABLE review_states (vocab_id TEXT NOT NULL PRIMARY KEY, ease REAL NOT NULL, interval_days INTEGER NOT NULL, repetitions INTEGER NOT NULL, due_at INTEGER NOT NULL, last_reviewed_at INTEGER);
        CREATE TABLE ai_cache (key TEXT NOT NULL PRIMARY KEY, value TEXT NOT NULL, created_at INTEGER NOT NULL);
        CREATE TABLE highlights (id TEXT NOT NULL PRIMARY KEY, book_id TEXT NOT NULL, paragraph_id TEXT NOT NULL, created_at INTEGER NOT NULL);
        INSERT INTO books VALUES ('b-trial', 'Trial Paper', 'Lee', 'pdf', '/tmp/t.pdf', NULL, 1700000000, NULL, NULL, 0.4, 'h1', 'reading', 1);
        INSERT INTO vocab_entries VALUES ('old-v1', 'significant', 'significant', 'Statistically significant.', 'b-trial', 'p-1', 'adj. 显著的', '统计显著', 'ai', 1700000010, 'learning', NULL);
        INSERT INTO vocab_entries VALUES ('old-v2', 'cohort', 'cohorts', 'Two cohorts.', 'b-trial', 'p-2', 'n. 队列', '受试队列', 'ai', 1700000020, 'mastered', 1700090000);
        INSERT INTO vocab_contexts VALUES ('ctx-1', 'old-v1', 'significant', 'Statistically significant.', 'b-trial', 'Trial Paper', 'p-1', '统计显著', 'ai', 1, 1700000010);
        INSERT INTO vocab_contexts VALUES ('ctx-2', 'old-v2', 'cohorts', 'Two cohorts.', 'b-trial', 'Trial Paper', 'p-2', '受试队列', 'ai', 1, 1700000020);
        INSERT INTO review_states VALUES ('old-v1', 2.6, 6, 2, 1700600000, 1700080000);
        INSERT INTO review_states VALUES ('old-v2', 2.8, 25, 4, 1702200000, 1700090000);
        INSERT INTO known_words VALUES ('cohort', 1700090000);
        INSERT INTO known_words VALUES ('ubiquitous', 1700095000);
        PRAGMA user_version = 4;
      ''');
      raw.close();

      preservePreUpgradeDatabaseSnapshotIfNeeded(dbFile);
      expect(File('${dbFile.path}.pre_v5.bak').existsSync(), isTrue);

      final upgraded = AppDatabase(
        DatabaseConnection(NativeDatabase(dbFile), closeStreamsSynchronously: true),
      );
      addTearDown(upgraded.close);

      final vocabItems = await upgraded.vocabDao.getAllVocabWithSource();
      expect(vocabItems, hasLength(2));
      final vSig = vocabItems.firstWhere((e) => e.entry.lemma == 'significant');
      final vCoh = vocabItems.firstWhere((e) => e.entry.lemma == 'cohort');
      expect(vSig.contexts.single.bookTitleSnapshot, 'Trial Paper');
      expect(vSig.reviewState!.intervalDays, 6);
      expect(vSig.profile!.legacyVocabId, 'old-v1');
      expect(vSig.profile!.lastReviewOutcome, VocabReviewOutcome.remembered);

      expect(vCoh.isMastered, isTrue);
      expect(vCoh.reviewState!.intervalDays, 25);
      expect(vCoh.profile!.legacyVocabId, 'old-v2');
      expect(vCoh.profile!.stateSource, VocabStateSource.unknown);

      final standalone = await upgraded.vocabDao.getStandaloneKnownProfiles();
      expect(standalone.map((p) => p.lemma).toList(), <String>['ubiquitous']);
      expect(standalone.single.stateSource, VocabStateSource.unknown);
    },
  );

  test(
    'L2 provenance & tracking: manual vs 21d algorithm graduation, 04:00 study-day lookup deduplication, non-exposure guard, and truthful explanations',
    () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final lexicon = buildL2TestLexicon();
      final svc = VocabService(
        vocabDao: db.vocabDao,
        aiClient: AiClient(vocabDao: db.vocabDao, proxyUrl: '', appSecret: ''),
      );

      final passiveGlosses = selectGlosses(
        paragraph: 'Ubiquitous cohorts showed significant differences.',
        userLevel: 4,
        density: GlossDensity.high,
        knownLemmas: const <String>{},
        vocabLemmas: const <String>{},
        lexicon: lexicon,
      );
      expect(passiveGlosses, isNotEmpty);
      expect(await db.select(db.vocabProfiles).get(), isEmpty);

      await svc.recordActiveWordLookup(
        lemma: 'significant',
        surface: 'significant',
        now: DateTime(2026, 12, 18, 10, 0),
      );
      await svc.recordActiveWordLookup(
        lemma: 'significant',
        surface: 'significant',
        now: DateTime(2026, 12, 19, 2, 30), // Before 04:00 -> still Dec 18!
      );
      var sigProf = (await db.vocabDao.getVocabProfile('significant'))!;
      expect(
        countLookupDaysWithinWindow(
          sigProf.recentLookupDays,
          DateTime(2026, 12, 19, 12),
        ),
        1,
      );

      await svc.recordActiveWordLookup(
        lemma: 'significant',
        surface: 'significant',
        now: DateTime(2026, 12, 19, 9, 15),
      );
      sigProf = (await db.vocabDao.getVocabProfile('significant'))!;
      expect(
        countLookupDaysWithinWindow(
          sigProf.recentLookupDays,
          DateTime(2026, 12, 19, 12),
        ),
        2,
      );

      final t0 = DateTime(2026, 12, 1, 10);
      await svc.saveWordToVocab(
        lemma: 'cohort',
        surface: 'cohort',
        sentence: 'The cohort remained stable.',
        bookId: 'b1',
        paragraphId: 'p1',
        dictSense: 'n. 受试队列',
        now: t0,
      );
      await db.vocabDao.upsertReviewState(
        ReviewStatesCompanion.insert(
          vocabId: (await db.vocabDao.getVocabByLemma('cohort'))!.id,
          ease: 2.6,
          intervalDays: 10,
          repetitions: 3,
          dueAt: t0,
        ),
      );
      final cohBefore =
          (await db.vocabDao.getVocabWithSourceByLemma('cohort'))!;
      final nextSm2 = await svc.submitReviewGrade(
        item: cohBefore,
        grade: 5,
        now: t0.add(const Duration(days: 10)),
      );
      expect(nextSm2.intervalDays, greaterThanOrEqualTo(21));
      final cohProf = (await db.vocabDao.getVocabProfile('cohort'))!;
      expect(cohProf.userState, VocabProfileUserState.mastered);
      expect(cohProf.stateSource, VocabStateSource.algorithm);

      final exp = explainWordProfileAndGloss(
        profile: sigProf,
        isKnownOrMastered: false,
        isLearningInVocab: false,
        wordLevel: 3,
        prefs: const ReadingPrefs(userLevel: 4, adaptiveGlossEnabled: true),
        asOf: DateTime(2026, 12, 19, 12),
      );
      expect(exp.glossReason, contains('2 天查过它'));
      expect(exp.ruleVersion, 1);
      expect(exp.glossReason.contains('%'), isFalse);
      expect(exp.glossReason.contains('词汇量'), isFalse);
    },
  );
}
