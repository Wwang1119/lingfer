import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/books_dao.dart';
import '../../../core/db/reader_dao.dart';
import '../../../core/db/vocab_dao.dart';
import 'v1_bookmarks.dart';

/// Migrates 1.2.9 (`origin/main`) reading progress, highlights, bookmarks,
/// known words (`companion_known_v1`), and saved vocabulary + review states
/// (`companion_saved_v1` & `companion_reviews_v1`) into v2 SQLite (`G1`).
class V1LegacyStateMigrator {
  const V1LegacyStateMigrator({
    required this.booksDao,
    required this.readerDao,
    required this.vocabDao,
  });

  final BooksDao booksDao;
  final ReaderDao readerDao;
  final VocabDao vocabDao;
  static const Uuid _uuid = Uuid();

  static int? mapV1VocabularyLevel(String? v1Name) {
    return switch (v1Name?.trim()) {
      'middleSchool' => 1,
      'highSchool' => 2,
      'cet4' => 3,
      'cet6' => 4,
      'kaoyan' || 'postgraduate' => 5,
      'ielts' || 'toefl' => 6,
      'gre' => 7,
      _ => null,
    };
  }

  /// Only a saved progress value may set progress. Bookmarks are independent.
  Future<int> restoreBookProgressAndMarks({
    required SharedPreferences? prefs,
    required String bookId,
    required List<String> candidateStableKeys,
  }) async {
    if (prefs == null || candidateStableKeys.isEmpty) return 0;
    final totalParas = await readerDao.countParagraphsForBook(bookId);
    if (totalParas <= 0) return 0;

    final paragraphs = await readerDao.getParagraphsForBookPaginated(
      bookId: bookId,
      limit: totalParas,
      offset: 0,
    );
    if (paragraphs.isEmpty) return 0;

    await restoreLegacyBookmarks(
      reader: readerDao,
      prefs: prefs,
      bookId: bookId,
      stableKeys: candidateStableKeys,
    );
    final existingHighlights = await readerDao.getHighlightedParagraphIds(
      bookId,
    );
    var insertedHighlights = 0;
    int? bestAnchorChunk;

    for (final stableKey in candidateStableKeys) {
      final chunkProgress = prefs.getInt('progress_topChunk_$stableKey');
      if (chunkProgress != null && chunkProgress >= 0) {
        bestAnchorChunk ??= chunkProgress;
      }
      for (final key in <String>[
        'highlights_chunk_$stableKey',
        'highlights_page_$stableKey',
      ]) {
        final raw = prefs.getString(key);
        if (raw == null || raw.trim().isEmpty) continue;
        insertedHighlights += await _importHighlightList(
          rawJson: raw,
          bookId: bookId,
          paragraphs: paragraphs,
          existingHighlightParaIds: existingHighlights,
        );
      }
    }

    if (bestAnchorChunk != null && bestAnchorChunk > 0) {
      final targetIdx = bestAnchorChunk.clamp(0, paragraphs.length - 1);
      final para = paragraphs[targetIdx];
      final pct = paragraphs.length <= 1
          ? 0.0
          : (targetIdx / (paragraphs.length - 1)).clamp(0.0, 1.0);
      await booksDao.updateReadingProgress(
        bookId: bookId,
        paragraphId: para.id,
        progressPercent: pct,
        openedAt: DateTime.now(),
      );
    }
    return insertedHighlights;
  }

  Future<int> _importHighlightList({
    required String rawJson,
    required String bookId,
    required List<Paragraph> paragraphs,
    required Set<String> existingHighlightParaIds,
  }) async {
    var added = 0;
    dynamic decoded;
    try {
      decoded = jsonDecode(rawJson);
    } on FormatException {
      return 0;
    }
    if (decoded is! List) return 0;
    for (final item in decoded) {
      if (item is! Map || item['x'] is! String) continue;
      final matched = _matchParagraphByExcerpt(
        paragraphs,
        (item['x'] as String).trim(),
      );
      if (matched == null || !existingHighlightParaIds.add(matched.id)) {
        continue;
      }
      final t = item['t'];
      await readerDao.ensureHighlight(
        id: _uuid.v4(),
        bookId: bookId,
        paragraphId: matched.id,
        now: t is int && t > 0 && t <= 8640000000000000
            ? DateTime.fromMillisecondsSinceEpoch(t)
            : DateTime.now(),
      );
      added++;
    }
    return added;
  }

  Paragraph? _matchParagraphByExcerpt(
    List<Paragraph> paragraphs,
    String rawExcerpt,
  ) {
    if (rawExcerpt.isEmpty) return null;
    final probe = rawExcerpt
        .replaceFirst(RegExp(r'…$'), '')
        .trim()
        .toLowerCase();
    if (probe.isEmpty) return null;
    Paragraph? match;
    for (final p in paragraphs) {
      if (!p.content.toLowerCase().contains(probe)) continue;
      if (match != null) return null;
      match = p;
    }
    return match;
  }

  /// Idempotently migrates `companion_known_v1`, `companion_saved_v1`, and
  /// `companion_reviews_v1` into `KnownWords`, `VocabEntries`, and `ReviewStates`.
  Future<({int knownCount, int vocabCount})> migrateKnownAndSavedVocab(
    SharedPreferences? prefs,
  ) async {
    if (prefs == null) return (knownCount: 0, vocabCount: 0);
    final now = DateTime.now();
    var knownAdded = 0;
    var vocabAdded = 0;

    final existingKnown = await vocabDao.getKnownLemmas();
    final rawKnown =
        prefs.getStringList('companion_known_v1') ?? const <String>[];
    for (final raw in rawKnown) {
      final lemma = raw.trim().toLowerCase();
      if (lemma.isEmpty || existingKnown.contains(lemma)) continue;
      await vocabDao.markWordKnown(lemma, now);
      existingKnown.add(lemma);
      knownAdded++;
    }

    final reviewsByKey = _parseV1Reviews(
      prefs.getString('companion_reviews_v1'),
    );
    final rawSaved = prefs.getString('companion_saved_v1');
    if (rawSaved == null || rawSaved.trim().isEmpty) {
      return (knownCount: knownAdded, vocabCount: 0);
    }

    final allBooks = await booksDao.getAllBooks();
    final bookParas = <String, List<Paragraph>>{};
    for (final b in allBooks) {
      final cnt = await readerDao.countParagraphsForBook(b.id);
      if (cnt > 0 && cnt <= 8000) {
        bookParas[b.id] = await readerDao.getParagraphsForBookPaginated(
          bookId: b.id,
          limit: cnt,
          offset: 0,
        );
      }
    }

    final decoded = jsonDecode(rawSaved);
    if (decoded is! List) return (knownCount: knownAdded, vocabCount: 0);

    for (final item in decoded) {
      if (item is! Map) continue;
      final word = (item['word'] as String? ?? '').trim().toLowerCase();
      final translation = (item['translation'] as String? ?? '').trim();
      if (word.isEmpty || translation.isEmpty) continue;
      if (await vocabDao.getVocabByLemma(word) != null) continue;

      final surface = (item['surface'] as String? ?? word).trim();
      final contextSentence = (item['context'] as String? ?? '').trim();
      final annotation = (item['annotation'] as String? ?? '').trim();
      final studyKey = (item['studyKey'] as String? ?? word).trim();

      var linkedBookId = '';
      var linkedParaId = '';
      if (contextSentence.length >= 6) {
        final lowerCtx = contextSentence.toLowerCase();
        outer:
        for (final entry in bookParas.entries) {
          for (final para in entry.value) {
            if (para.content.toLowerCase().contains(lowerCtx)) {
              linkedBookId = entry.key;
              linkedParaId = para.id;
              break outer;
            }
          }
        }
      }

      final rev = reviewsByKey[studyKey] ?? reviewsByKey[word];
      final streak = rev?.streak ?? 0;
      const v1Intervals = <int>[0, 1, 3, 7, 14, 30, 60];
      final intervalDays = v1Intervals[streak.clamp(0, 6)];
      final vocabId = _uuid.v4();

      await vocabDao.addVocabEntryWithInitialReview(
        entry: VocabEntriesCompanion.insert(
          id: vocabId,
          lemma: word,
          surface: surface.isEmpty ? word : surface,
          sentence: contextSentence,
          bookId: linkedBookId,
          paragraphId: linkedParaId,
          dictSense: translation,
          contextSense: annotation.isNotEmpty ? annotation : translation,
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
      vocabAdded++;
    }

    return (knownCount: knownAdded, vocabCount: vocabAdded);
  }

  Map<String, ({DateTime due, int streak, DateTime? lastReviewed})>
  _parseV1Reviews(String? raw) {
    final out =
        <String, ({DateTime due, int streak, DateTime? lastReviewed})>{};
    if (raw == null || raw.isEmpty) return out;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return out;
      decoded.forEach((k, v) {
        if (v is! Map) return;
        final due = DateTime.tryParse(v['due']?.toString() ?? '');
        if (due == null) return;
        final streak = ((v['streak'] as num?)?.toInt() ?? 0).clamp(0, 6);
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
