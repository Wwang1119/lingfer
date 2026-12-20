import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/tables.dart';
import 'package:lingfer/features/lexicon/data/lexicon_repository.dart';
import 'package:lingfer/features/lexicon/domain/gloss_selector.dart';
import 'package:lingfer/features/lexicon/domain/lexicon_models.dart';
import 'package:lingfer/features/vocab/data/vocab_service.dart';
import 'package:lingfer/features/vocab/domain/review_quiz_engine.dart';
import 'package:lingfer/features/vocab/domain/sm2.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as raw_sql;

LexiconDataSource buildL1TestLexicon() => InMemoryLexiconDataSource(
      stopwords: const <String>{'the', 'was', 'a', 'she', 'of'},
      forms: const <String, String>{
        'made': 'make',
        'analyses': 'analysis',
        'studied': 'study',
      },
      entries: const <String, LexiconEntry>{
        'significant': LexiconEntry(
          word: 'significant',
          phonetic: 'sɪɡˈnɪfɪkənt',
          level: 4,
          frq: 1200,
          shortZh: '显著的',
          fullZh: 'adj. 显著的；重要的',
        ),
        'make': LexiconEntry(
          word: 'make',
          phonetic: 'meɪk',
          level: 1,
          frq: 50,
          shortZh: '作出',
          fullZh: 'v. 作出；制造',
        ),
        'analysis': LexiconEntry(
          word: 'analysis',
          phonetic: '',
          level: 3,
          frq: 900,
          shortZh: '分析',
          fullZh: 'n. 分析',
        ),
        'austere': LexiconEntry(
          word: 'austere',
          phonetic: '',
          level: 7,
          frq: 9400,
          shortZh: '严峻朴素',
          fullZh: 'adj. 严峻朴素',
        ),
        'ephemeral': LexiconEntry(
          word: 'ephemeral',
          phonetic: '',
          level: 8,
          frq: 9500,
          shortZh: '转瞬即逝',
          fullZh: 'adj. 转瞬即逝',
        ),
        'poignant': LexiconEntry(
          word: 'poignant',
          phonetic: '',
          level: 8,
          frq: 9600,
          shortZh: '辛酸悲切',
          fullZh: 'adj. 辛酸悲切',
        ),
      },
    );

void main() {
  test(
    'L1 schemaVersion 3 -> 4 migration backfills vocab_contexts with title snapshot & sense provenance',
    () async {
      final dir = await Directory.systemTemp.createTemp('lingfer_mig_v3_v4_');
      final dbFile = File(p.join(dir.path, 'v3_snapshot.sqlite'));
      addTearDown(() async {
        if (dir.existsSync()) await dir.delete(recursive: true);
      });

      final raw = raw_sql.sqlite3.open(dbFile.path);
      raw.execute('''
        CREATE TABLE books (id TEXT NOT NULL PRIMARY KEY, title TEXT NOT NULL, author TEXT NOT NULL, source_type TEXT NOT NULL, file_path TEXT NOT NULL, cover_path TEXT, added_at INTEGER NOT NULL, last_opened_at INTEGER, progress_paragraph_id TEXT, progress_percent REAL NOT NULL DEFAULT 0.0, content_hash TEXT, reading_mode TEXT, show_inline_zh INTEGER NOT NULL DEFAULT 1);
        CREATE TABLE chapters (id TEXT NOT NULL PRIMARY KEY, book_id TEXT NOT NULL, "index" INTEGER NOT NULL, title TEXT NOT NULL);
        CREATE TABLE paragraphs (id TEXT NOT NULL PRIMARY KEY, book_id TEXT NOT NULL, chapter_id TEXT NOT NULL, "index" INTEGER NOT NULL, text TEXT NOT NULL);
        CREATE TABLE known_words (lemma TEXT NOT NULL PRIMARY KEY, marked_at INTEGER NOT NULL);
        CREATE TABLE vocab_entries (id TEXT NOT NULL PRIMARY KEY, lemma TEXT NOT NULL, surface TEXT NOT NULL, sentence TEXT NOT NULL, book_id TEXT NOT NULL, paragraph_id TEXT NOT NULL, dict_sense TEXT NOT NULL, context_sense TEXT NOT NULL, created_at INTEGER NOT NULL, status TEXT NOT NULL DEFAULT 'learning', mastered_at INTEGER);
        CREATE TABLE review_states (vocab_id TEXT NOT NULL PRIMARY KEY, ease REAL NOT NULL, interval_days INTEGER NOT NULL, repetitions INTEGER NOT NULL, due_at INTEGER NOT NULL, last_reviewed_at INTEGER);
        CREATE TABLE ai_cache (key TEXT NOT NULL PRIMARY KEY, value TEXT NOT NULL, created_at INTEGER NOT NULL);
        CREATE TABLE highlights (id TEXT NOT NULL PRIMARY KEY, book_id TEXT NOT NULL, paragraph_id TEXT NOT NULL, created_at INTEGER NOT NULL);
        INSERT INTO books VALUES ('p-stat', 'Biostatistics Notes', 'Chen', 'pdf', '/tmp/b.pdf', NULL, 1700000000, NULL, NULL, 0.2, 'h1', 'reading', 1);
        INSERT INTO vocab_entries VALUES ('v-sig', 'significant', 'significant', 'The difference was statistically significant.', 'p-stat', 'para-1', 'adj. 显著的；重要的', '统计显著', 1700000050, 'learning', NULL);
        INSERT INTO review_states VALUES ('v-sig', 2.5, 1, 1, 1700086400, 1700000050);
        PRAGMA user_version = 3;
      ''');
      raw.close();

      final upgraded = AppDatabase(
        DatabaseConnection(NativeDatabase(dbFile), closeStreamsSynchronously: true),
      );
      addTearDown(upgraded.close);

      final item = (await upgraded.vocabDao.getAllVocabWithSource()).single;
      expect(item.entry.senseSource, VocabSenseSource.ai);
      expect(item.contexts, hasLength(1));
      expect(item.primaryContext!.id, 'ctx_v-sig');
      expect(item.primaryContext!.bookTitleSnapshot, 'Biostatistics Notes');
      expect(item.primaryContext!.contextSense, '统计显著');
      expect(item.primaryContext!.senseSource, VocabSenseSource.ai);
      expect(item.reviewState!.intervalDays, 1);
    },
  );

  test(
    'L1 edge cases: abbreviations, soft hyphen healing, compounds, inflections, user edit protection, and deleting last sentence keeps meaning review',
    () async {
      const rawAcademic =
          'Prior studies, e.g., Dr. Smith et al. (Fig. 2), showed state-of-the-\nart and signifi-\ncant gains. Next sentence.';
      final extracted = extractSentenceAroundOffset(
        rawAcademic,
        rawAcademic.indexOf('signifi'),
      );
      expect(
        extracted,
        'Prior studies, e.g., Dr. Smith et al. (Fig. 2), showed state-of-the-art and significant gains.',
      );
      expect(
        buildClozeSentence(
          sentence: 'She made a significant contribution.',
          surface: 'made',
          lemma: 'make',
        ),
        'She ______ a significant contribution.',
      );
      expect(
        buildClozeSentence(
          sentence: 'These analyses revealed state-of-the-art precision.',
          surface: 'state-of-the-art',
          lemma: 'state-of-the-art',
        ),
        'These analyses revealed ______ precision.',
      );
      expect(
        buildClozeSentence(
          sentence: 'These analyses revealed subtle shifts.',
          surface: 'analyses',
          lemma: 'analysis',
        ),
        'These ______ revealed subtle shifts.',
      );

      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final lexicon = buildL1TestLexicon();
      final onlineAi = AiClient(
        vocabDao: db.vocabDao,
        httpClient: MockClient(
          (_) async => http.Response.bytes(
            utf8.encode(jsonEncode(<String, dynamic>{'sense_zh': '模型覆盖义'})),
            200,
          ),
        ),
        proxyUrl: 'https://proxy.example.com',
        appSecret: 'sec',
        fixedInstallId: '550e8400-e29b-41d4-a716-446655440000',
      );
      final svc = VocabService(vocabDao: db.vocabDao, aiClient: onlineAi);
      final now = DateTime(2026, 12, 18, 10);

      await svc.saveWordToVocab(
        lemma: 'significant',
        surface: 'significant',
        sentence: 'ColumnA broken ColumnB significant text.',
        bookId: 'b1',
        paragraphId: 'p1',
        dictSense: 'adj. 显著的；重要的',
        contextSense: '统计显著',
        now: now,
      );
      var item = (await db.vocabDao.getAllVocabWithSource()).single;

      await svc.editContextAndWord(
        entry: item.entry,
        contextId: item.primaryContext!.id,
        correctedWord: 'significant',
        sentence: 'The difference was statistically significant.',
        contextSense: '统计学上显著的',
        lexicon: lexicon,
      );
      item = (await db.vocabDao.getAllVocabWithSource()).single;
      expect(item.primaryContext!.senseSource, VocabSenseSource.user);
      expect(
        await svc.backfillContextSenseIfNeeded(
          item.entry,
          targetContext: item.primaryContext,
        ),
        '统计学上显著的',
      );

      await svc.deleteSingleContext(
        vocabId: item.entry.id,
        contextId: item.primaryContext!.id,
      );
      item = (await db.vocabDao.getAllVocabWithSource()).single;
      expect(item.contexts, isEmpty);
      expect(item.entry.sentence, isEmpty);
      final due = await db.vocabDao.getDueReviews(asOf: now);
      expect(due, hasLength(1));
      final choices = buildReviewQuizChoices(
        lemma: due.single.entry.lemma,
        contextSense: due.single.entry.contextSense,
        dictSense: due.single.entry.dictSense,
        lexicon: lexicon,
        randomSeed: 7,
      );
      expect(choices.where((c) => c.isCorrect), hasLength(1));
    },
  );
}
