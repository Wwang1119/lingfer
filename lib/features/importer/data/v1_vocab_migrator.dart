import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/books_dao.dart';
import '../../../core/db/reader_dao.dart';
import '../../../core/db/vocab_dao.dart';
import '../../../core/db/tables.dart';
import 'v1_bookmarks.dart';
import 'v1_text_anchors.dart';

/// Restores 1.2.9 reading state as well as 2.1.x companion data including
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
      'middleSchool' || 'zhongkao' => 1,
      'highSchool' || 'gaokao' => 2,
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
    final stored = prefs.getKeys();
    final relevant = candidateStableKeys
        .where(
          (key) => stored.any(
            (name) =>
                name.endsWith('_$key') ||
                name.startsWith('progress_page_${key}_'),
          ),
        )
        .toList();
    if (relevant.isEmpty) return 0;
    final totalParas = await readerDao.countParagraphsForBook(bookId);
    if (totalParas <= 0) return 0;

    final paragraphs = await readerDao.getParagraphsForBookPaginated(
      bookId: bookId,
      limit: totalParas,
      offset: 0,
    );
    if (paragraphs.isEmpty) return 0;

    final book = await booksDao.getBookById(bookId);
    final needChunks = relevant.any(
      (key) =>
          stored.contains('progress_topChunk_$key') ||
          stored.contains('bookmarks_chunk_$key') ||
          stored.contains('bookmark_chunk_$key'),
    );
    final anchors = book != null && needChunks
        ? await LegacyTextAnchors.load(book, paragraphs)
        : const <int, LegacyAnchor>{};
    await restoreLegacyBookmarks(
      anchors: anchors,
      preserveUnknownProgress: true,
      reader: readerDao,
      prefs: prefs,
      bookId: bookId,
      stableKeys: relevant,
    );
    final existingHighlights = await readerDao.getHighlightedParagraphIds(
      bookId,
    );
    var insertedHighlights = 0;
    int? bestAnchorChunk;

    for (final stableKey in relevant) {
      final chunkProgress = prefs.get('progress_topChunk_$stableKey');
      if (chunkProgress is int && chunkProgress >= 0) {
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

    final found = anchors[bestAnchorChunk];
    if (found != null &&
        book != null &&
        book.progressPercent == 0 &&
        book.progressOffset == null) {
      await booksDao.updateReadingProgress(
        bookId: bookId,
        paragraphId: found.paragraphId,
        textOffset: found.offset,
        progressPercent: (found.index + found.fraction) / totalParas,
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
        .replaceAll(RegExp(r'\s+'), ' ')
        .toLowerCase();
    if (probe.isEmpty) return null;
    Paragraph? match;
    for (final p in paragraphs) {
      if (!p.content
          .toLowerCase()
          .replaceAll(RegExp(r'\s+'), ' ')
          .contains(probe)) {
        continue;
      }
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
      if (lemma.isEmpty ||
          existingKnown.contains(lemma) ||
          await vocabDao.getVocabByLemma(lemma) != null) {
        continue;
      }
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

    final decoded = jsonDecode(rawSaved);
    if (decoded is! List) {
      throw const FormatException('Invalid saved vocabulary');
    }
    var malformed = false;
    String field(Object? value) => value is String ? value.trim() : '';
    for (final item in decoded) {
      if (item is! Map) {
        malformed = true;
        continue;
      }
      final word = field(item['word']).toLowerCase();
      final translation = field(item['translation']);
      if (word.isEmpty || translation.isEmpty) {
        malformed = true;
        continue;
      }
      final surface = field(item['surface']);
      final contextSentence = field(item['context']);
      final annotation = field(item['annotation']);
      final studyKey = field(item['studyKey']);
      final found = await readerDao.uniqueLegacySentence(contextSentence);
      final linkedBookId = found?.bookId ?? '';
      final linkedParaId = found?.id ?? '';
      final existing = await vocabDao.getVocabByLemma(word);
      final sense = annotation.isEmpty ? translation : annotation;
      final source = annotation.isEmpty
          ? VocabSenseSource.dictionary
          : VocabSenseSource.none;
      if (existing != null) {
        if (contextSentence.isEmpty) continue;
        final contexts = await vocabDao.getContextsForVocab(existing.id);
        final same = contexts
            .where((c) => c.sentence.trim() == contextSentence)
            .firstOrNull;
        if (same != null) {
          if (same.bookId.isEmpty &&
              same.paragraphId.isEmpty &&
              found != null) {
            await vocabDao.relinkVocabContextSource(
              vocabId: existing.id,
              contextId: same.id,
              bookId: found.bookId,
              paragraphId: found.id,
              bookTitleSnapshot:
                  (await booksDao.getBookById(found.bookId))?.title ?? '',
            );
          }
          continue;
        }
        final title = found == null
            ? ''
            : (await booksDao.getBookById(found.bookId))?.title ?? '';
        await vocabDao.insertVocabContext(
          contextCompanion: VocabContextsCompanion.insert(
            id: _uuid.v4(),
            vocabId: existing.id,
            surface: surface.isEmpty ? word : surface,
            sentence: contextSentence,
            bookId: linkedBookId,
            bookTitleSnapshot: Value(title),
            paragraphId: linkedParaId,
            contextSense: sense,
            senseSource: Value(source),
            createdAt: now,
          ),
          makePrimary: contexts.isEmpty,
        );
        continue;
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
      vocabAdded++;
    }

    if (malformed) {
      throw const FormatException('Invalid saved vocabulary entry');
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
