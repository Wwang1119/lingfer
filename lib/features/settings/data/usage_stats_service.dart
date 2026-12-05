import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/books_dao.dart';
import '../../../core/db/providers.dart';
import '../../../core/db/vocab_dao.dart';
import '../data/reading_prefs.dart';

/// Builds privacy-preserving local usage statistics JSON containing counts and
/// preferences only — never reading content or personal data (`T6.3`).
class UsageStatsService {
  const UsageStatsService({
    required BooksDao booksDao,
    required VocabDao vocabDao,
  })  : _booksDao = booksDao,
        _vocabDao = vocabDao;

  final BooksDao _booksDao;
  final VocabDao _vocabDao;

  Future<String> exportStatsJson(ReadingPrefs prefs) async {
    final books = await _booksDao.getAllBooks();
    final vocab = await _vocabDao.getAllVocabWithSource();
    final known = await _vocabDao.getKnownLemmas();

    final activeDays = <String>{
      for (final b in books)
        if (b.lastOpenedAt != null) _dayKey(b.lastOpenedAt!),
      for (final v in vocab) _dayKey(v.entry.createdAt),
      for (final v in vocab)
        if (v.reviewState?.lastReviewedAt != null)
          _dayKey(v.reviewState!.lastReviewedAt!),
    };

    final totalReviewRepetitions = vocab.fold<int>(
      0,
      (sum, item) => sum + (item.reviewState?.repetitions ?? 0),
    );

    final payload = <String, dynamic>{
      'schemaVersion': 1,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'activeDaysCount': activeDays.length,
      'booksCount': books.length,
      'savedVocabCount': vocab.length,
      'knownWordsMarkedCount': known.length,
      'completedReviewsCount': totalReviewRepetitions,
      'preferences': <String, dynamic>{
        'userLevel': prefs.userLevel,
        'glossEnabled': prefs.glossEnabled,
        'glossDensity': prefs.glossDensity.name,
        'readerFontSize': prefs.readerFontSize,
      },
    };

    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  static String _dayKey(DateTime dt) {
    final l = dt.toLocal();
    return '${l.year}-${l.month.toString().padLeft(2, '0')}-${l.day.toString().padLeft(2, '0')}';
  }
}

final usageStatsServiceProvider = Provider<UsageStatsService>((ref) {
  return UsageStatsService(
    booksDao: ref.watch(booksDaoProvider),
    vocabDao: ref.watch(vocabDaoProvider),
  );
});
