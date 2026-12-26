import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/books_dao.dart';
import '../../../core/db/reader_dao.dart';
import '../../../core/db/vocab_dao.dart';
import '../../../core/db/tables.dart';
import 'v1_migration_history.dart';

typedef _Review = ({DateTime due, int streak, DateTime? lastReviewed});

class V1LearningImport {
  V1LearningImport(this.booksDao, this.readerDao, this.vocabDao);
  final BooksDao booksDao;
  final ReaderDao readerDao;
  final VocabDao vocabDao;
  late V1MigrationHistory _history;
  static const Uuid _uuid = Uuid();
  final _now = DateTime.now();

  Future<({int knownCount, int vocabCount})> run(
    SharedPreferences? prefs,
  ) async {
    if (prefs == null) return (knownCount: 0, vocabCount: 0);
    _history = await V1MigrationHistory.open(vocabDao.attachedDatabase);
    final knownAdded = await _known(prefs);
    final rawSaved = prefs.getString('companion_saved_v1');
    if (rawSaved == null || rawSaved.trim().isEmpty) {
      return (knownCount: knownAdded, vocabCount: 0);
    }
    final decoded = jsonDecode(rawSaved);
    if (decoded is! List) {
      throw const FormatException('Invalid saved vocabulary');
    }
    final reviews = _parseV1Reviews(prefs.getString('companion_reviews_v1'));
    var vocabAdded = 0, malformed = false;
    for (final item in decoded) {
      final legacy = _LegacyWord.read(item);
      if (legacy == null) {
        malformed = true;
        continue;
      }
      final review = reviews[legacy.studyKey] ?? reviews[legacy.word];
      final added = await vocabDao.transaction(() => _word(legacy, review));
      if (added) vocabAdded++;
    }
    if (malformed) {
      throw const FormatException('Invalid saved vocabulary entry');
    }
    return (knownCount: knownAdded, vocabCount: vocabAdded);
  }

  Future<int> _known(SharedPreferences prefs) async {
    final words = prefs.getStringList('companion_known_v1') ?? const <String>[];
    if (words.isEmpty) return 0;
    final known = await vocabDao.getKnownLemmas();
    var added = 0;
    for (final raw in words) {
      final lemma = raw.trim().toLowerCase();
      if (lemma.isEmpty) continue;
      final key = V1MigrationHistory.key(['known', lemma]);
      await vocabDao.transaction(() async {
        if (await _history.lookup(key) != null) return;
        if (!known.contains(lemma) &&
            await vocabDao.getVocabByLemma(lemma) == null) {
          await vocabDao.markWordKnown(lemma, _now);
          known.add(lemma);
          added++;
        }
        await _history.remember(key);
      });
    }
    return added;
  }

  /// IDs only remain pending for this exact sentence while its book is
  /// missing. A removed, moved or edited example is never added back.
  Future<void> _link(String key, String id, _LegacyWord row) async {
    final current = await (vocabDao.select(
      vocabDao.vocabContexts,
    )..where((c) => c.id.equals(id))).getSingleOrNull();
    if (current != null &&
        current.sentence.trim() == row.sentence &&
        current.bookId.isEmpty &&
        current.paragraphId.isEmpty &&
        (await vocabDao.getVocabByLemma(row.word))?.id == current.vocabId) {
      final match = await readerDao.uniqueLegacySentence(row.sentence);
      if (match == null) return;
      await vocabDao.relinkVocabContextSource(
        vocabId: current.vocabId,
        contextId: current.id,
        bookId: match.bookId,
        paragraphId: match.id,
        bookTitleSnapshot:
            (await booksDao.getBookById(match.bookId))?.title ?? '',
      );
    }
    await _history.remember(key);
  }

  Future<bool> _word(_LegacyWord row, _Review? rev) async {
    final word = row.word;
    final contextSentence = row.sentence;
    final key = V1MigrationHistory.key(['saved', word, contextSentence]);
    final recorded = await _history.lookup(key);
    if (recorded != null) {
      if (recorded.isNotEmpty) await _link(key, recorded, row);
      return false;
    }
    final existing = await vocabDao.getVocabByLemma(word);
    if (existing != null && contextSentence.isEmpty) {
      await _history.remember(key);
      return false;
    }
    final contexts = existing == null
        ? null
        : await vocabDao.getContextsForVocab(existing.id);
    final same = contexts
        ?.where((c) => c.sentence.trim() == contextSentence)
        .firstOrNull;
    if (same != null) {
      await _history.remember(key, same.id);
      await _link(key, same.id, row);
      return false;
    }
    final now = _now;
    final translation = row.translation;
    final surface = row.surface;
    final sense = row.sense;
    final source = row.source;
    final found = await readerDao.uniqueLegacySentence(contextSentence);
    final linkedBookId = found?.bookId ?? '';
    final linkedParaId = found?.id ?? '';
    final pending = found == null && contextSentence.isNotEmpty;
    if (existing != null) {
      final id = _uuid.v4();
      await vocabDao.insertVocabContext(
        contextCompanion: VocabContextsCompanion.insert(
          id: id,
          vocabId: existing.id,
          surface: surface,
          sentence: contextSentence,
          bookId: linkedBookId,
          paragraphId: linkedParaId,
          bookTitleSnapshot: Value(
            found == null
                ? ''
                : (await booksDao.getBookById(found.bookId))?.title ?? '',
          ),
          contextSense: sense,
          senseSource: Value(source),
          createdAt: now,
        ),
        makePrimary: contexts!.isEmpty,
      );
      await _history.remember(key, pending ? id : '');
      return false;
    }
    final streak = rev?.streak ?? 0;
    const v1Intervals = <int>[0, 1, 3, 7, 14, 30, 60];
    final intervalDays = v1Intervals[streak.clamp(0, 6)];
    final vocabId = _uuid.v4();

    await vocabDao.addVocabEntryWithInitialReview(
      entry: VocabEntriesCompanion.insert(
        id: vocabId,
        lemma: word,
        surface: surface,
        sentence: contextSentence,
        bookId: linkedBookId,
        paragraphId: linkedParaId,
        dictSense: translation,
        contextSense: sense,
        senseSource: Value(source),
        createdAt: rev?.lastReviewed ?? now,
      ),
      initialReview: ReviewStatesCompanion.insert(
        vocabId: vocabId,
        ease: 2.5,
        intervalDays: intervalDays,
        repetitions: streak,
        dueAt: rev?.due ?? now,
        lastReviewedAt: Value<DateTime?>(rev?.lastReviewed),
      ),
    );
    final pendingId = pending
        ? (await vocabDao.getContextsForVocab(vocabId)).single.id
        : '';
    await _history.remember(key, pendingId);
    return true;
  }

  Map<String, _Review> _parseV1Reviews(String? raw) {
    final out = <String, _Review>{};
    if (raw == null || raw.isEmpty) return out;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return out;
      decoded.forEach((k, v) {
        if (v is! Map) return;
        final due = DateTime.tryParse(v['due']?.toString() ?? '');
        if (due == null) return;
        final streak = (int.tryParse(v['streak']?.toString() ?? '') ?? 0).clamp(
          0,
          6,
        );
        final last = DateTime.tryParse(v['lastReviewed']?.toString() ?? '');
        out[k.toString()] = (
          due: due.toLocal(),
          streak: streak,
          lastReviewed: last?.toLocal(),
        );
      });
    } catch (_) {}
    return out;
  }
}

class _LegacyWord {
  const _LegacyWord(
    this.word,
    this.surface,
    this.sentence,
    this.translation,
    this.annotation,
    this.studyKey,
  );
  final String word, surface, sentence, translation, annotation, studyKey;

  String get sense => annotation.isEmpty ? translation : annotation;
  String get source =>
      annotation.isEmpty ? VocabSenseSource.dictionary : VocabSenseSource.none;

  static _LegacyWord? read(Object? item) {
    if (item is! Map) return null;
    String field(String key) =>
        item[key] is String ? (item[key] as String).trim() : '';
    final word = field('word').toLowerCase();
    final translation = field('translation');
    if (word.isEmpty || translation.isEmpty) return null;
    final surface = field('surface');
    return _LegacyWord(
      word,
      surface.isEmpty ? word : surface,
      field('context'),
      translation,
      field('annotation'),
      field('studyKey'),
    );
  }
}
