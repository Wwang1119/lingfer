import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/books_dao.dart';
import '../../../core/db/reader_dao.dart';
import '../../../core/db/vocab_dao.dart';
import 'v1_bookmarks.dart';
import 'v1_learning_import.dart';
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

  /// A retry may link a surviving context once its original book is present.
  Future<({int knownCount, int vocabCount})> migrateKnownAndSavedVocab(
    SharedPreferences? prefs,
  ) => V1LearningImport(booksDao, readerDao, vocabDao).run(prefs);
}
