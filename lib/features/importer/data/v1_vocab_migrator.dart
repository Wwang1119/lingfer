import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/books_dao.dart';
import '../../../core/db/reader_dao.dart';
import '../../../core/db/vocab_dao.dart';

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

  /// Restores 1.2.9 highlights (matched by original excerpt text first, chunk
  /// proportion fallback second) and reading progress / bookmarks for [bookId].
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

    final existingHighlights =
        await readerDao.getHighlightedParagraphIds(bookId);
    var insertedHighlights = 0;
    int? bestAnchorChunk;

    for (final stableKey in candidateStableKeys) {
      final chunkProgress = prefs.getInt('progress_topChunk_$stableKey');
      if (chunkProgress != null && chunkProgress > 0) {
        bestAnchorChunk = chunkProgress;
      }
      final singleBookmark = prefs.getInt('bookmark_chunk_$stableKey') ??
          prefs.getInt('bookmark_page_$stableKey');
      if (bestAnchorChunk == null &&
          singleBookmark != null &&
          singleBookmark > 0) {
        bestAnchorChunk = singleBookmark;
      }
      bestAnchorChunk ??= _firstBookmarkIndex(
        prefs.getString('bookmarks_chunk_$stableKey') ??
            prefs.getString('bookmarks_page_$stableKey'),
      );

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

  int? _firstBookmarkIndex(String? rawJson) {
    if (rawJson == null || rawJson.isEmpty) return null;
    try {
      final list = jsonDecode(rawJson);
      if (list is! List) return null;
      for (final item in list) {
        if (item is Map && item['i'] is int && (item['i'] as int) > 0) {
          return item['i'] as int;
        }
      }
    } catch (_) {}
    return null;
  }

  Future<int> _importHighlightList({
    required String rawJson,
    required String bookId,
    required List<Paragraph> paragraphs,
    required Set<String> existingHighlightParaIds,
  }) async {
    var added = 0;
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! List) return 0;
      for (final item in decoded) {
        if (item is! Map) continue;
        final unitIdx = item['i'];
        final rawExcerpt = (item['x'] as String? ?? '').trim();
        final createdMs = item['t'];
        Paragraph? matched = _matchParagraphByExcerpt(paragraphs, rawExcerpt);
        if (matched == null && unitIdx is int && unitIdx >= 0) {
          matched = paragraphs[unitIdx.clamp(0, paragraphs.length - 1)];
        }
        if (matched == null || existingHighlightParaIds.contains(matched.id)) {
          continue;
        }
        existingHighlightParaIds.add(matched.id);
        final ts = createdMs is int
            ? DateTime.fromMillisecondsSinceEpoch(createdMs)
            : DateTime.now();
        await readerDao.toggleHighlight(
          id: _uuid.v4(),
          bookId: bookId,
          paragraphId: matched.id,
          now: ts,
        );
        added++;
      }
    } catch (_) {
      // Never block book migration if an optional highlight payload is damaged.
    }
    return added;
  }

  Paragraph? _matchParagraphByExcerpt(
    List<Paragraph> paragraphs,
    String rawExcerpt,
  ) {
    if (rawExcerpt.isEmpty) return null;
    var probe = rawExcerpt.endsWith('…')
        ? rawExcerpt.substring(0, rawExcerpt.length - 1).trim()
        : rawExcerpt;
    if (probe.length > 48) {
      probe = probe.substring(0, 48).trim();
    }
    if (probe.length < 4) return null;
    final lowerProbe = probe.toLowerCase();
    for (final p in paragraphs) {
      if (p.content.toLowerCase().contains(lowerProbe)) {
        return p;
      }
    }
    return null;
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
    final rawKnown = prefs.getStringList('companion_known_v1') ?? const <String>[];
    for (final raw in rawKnown) {
      final lemma = raw.trim().toLowerCase();
      if (lemma.isEmpty || existingKnown.contains(lemma)) continue;
      await vocabDao.markWordKnown(lemma, now);
      existingKnown.add(lemma);
      knownAdded++;
    }

    final reviewsByKey = _parseV1Reviews(prefs.getString('companion_reviews_v1'));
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
    final out = <String, ({DateTime due, int streak, DateTime? lastReviewed})>{};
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
