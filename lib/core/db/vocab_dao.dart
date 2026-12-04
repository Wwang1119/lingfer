import 'package:drift/drift.dart';

import '../../app/strings.dart';
import 'app_database.dart';
import 'tables.dart';

part 'vocab_dao.g.dart';

/// Joined projection of a vocabulary entry with its source book title and review state.
class VocabWithSource {
  const VocabWithSource({
    required this.entry,
    required this.bookTitle,
    required this.bookExists,
    this.reviewState,
  });

  final VocabEntry entry;
  final String bookTitle;
  final bool bookExists;
  final ReviewState? reviewState;
}

@DriftAccessor(
  tables: <Type>[KnownWords, VocabEntries, ReviewStates, AiCache, Books],
)
class VocabDao extends DatabaseAccessor<AppDatabase> with _$VocabDaoMixin {
  VocabDao(super.db);

  // Known words
  Stream<Set<String>> watchKnownLemmas() {
    return select(knownWords)
        .watch()
        .map((rows) => rows.map((r) => r.lemma).toSet());
  }

  Future<Set<String>> getKnownLemmas() async {
    final rows = await select(knownWords).get();
    return rows.map((r) => r.lemma).toSet();
  }

  Future<void> markWordKnown(String lemma, DateTime markedAt) {
    return into(knownWords).insertOnConflictUpdate(
      KnownWordsCompanion.insert(
        lemma: lemma.toLowerCase().trim(),
        markedAt: markedAt,
      ),
    );
  }

  Future<void> unmarkWordKnown(String lemma) {
    return (delete(knownWords)
          ..where((t) => t.lemma.equals(lemma.toLowerCase().trim())))
        .go();
  }

  // Vocab entries & Review states
  Stream<Set<String>> watchVocabLemmas() {
    return select(vocabEntries)
        .watch()
        .map((rows) => rows.map((r) => r.lemma).toSet());
  }

  Future<VocabEntry?> getVocabByLemma(String lemma) {
    return (select(vocabEntries)
          ..where((t) => t.lemma.equals(lemma.toLowerCase().trim()))
          ..orderBy(<OrderingTerm Function(VocabEntries)>[
            (t) => OrderingTerm.asc(t.createdAt),
          ])
          ..limit(1))
        .getSingleOrNull();
  }

  Future<VocabWithSource?> getVocabWithSourceByLemma(String lemma) async {
    final query = select(vocabEntries).join(<Join<HasResultSet, dynamic>>[
      leftOuterJoin(books, books.id.equalsExp(vocabEntries.bookId)),
      leftOuterJoin(
        reviewStates,
        reviewStates.vocabId.equalsExp(vocabEntries.id),
      ),
    ])
      ..where(vocabEntries.lemma.equals(lemma.toLowerCase().trim()))
      ..orderBy(<OrderingTerm>[OrderingTerm.asc(vocabEntries.createdAt)])
      ..limit(1);

    final row = await query.getSingleOrNull();
    if (row == null) {
      return null;
    }
    return _mapJoinedRow(row);
  }

  Stream<List<VocabWithSource>> watchAllVocabWithSource() {
    final query = select(vocabEntries).join(<Join<HasResultSet, dynamic>>[
      leftOuterJoin(books, books.id.equalsExp(vocabEntries.bookId)),
      leftOuterJoin(
        reviewStates,
        reviewStates.vocabId.equalsExp(vocabEntries.id),
      ),
    ])
      ..orderBy(<OrderingTerm>[OrderingTerm.desc(vocabEntries.createdAt)]);

    return query.watch().map((rows) => rows.map(_mapJoinedRow).toList());
  }

  Future<List<VocabWithSource>> getAllVocabWithSource() async {
    final query = select(vocabEntries).join(<Join<HasResultSet, dynamic>>[
      leftOuterJoin(books, books.id.equalsExp(vocabEntries.bookId)),
      leftOuterJoin(
        reviewStates,
        reviewStates.vocabId.equalsExp(vocabEntries.id),
      ),
    ])
      ..orderBy(<OrderingTerm>[OrderingTerm.desc(vocabEntries.createdAt)]);

    final rows = await query.get();
    return rows.map(_mapJoinedRow).toList();
  }

  Future<List<VocabWithSource>> getDueReviews({
    required DateTime asOf,
    int limit = 20,
  }) async {
    final query = select(vocabEntries).join(<Join<HasResultSet, dynamic>>[
      innerJoin(
        reviewStates,
        reviewStates.vocabId.equalsExp(vocabEntries.id),
      ),
      leftOuterJoin(books, books.id.equalsExp(vocabEntries.bookId)),
    ])
      ..where(reviewStates.dueAt.isSmallerOrEqualValue(asOf))
      ..orderBy(<OrderingTerm>[OrderingTerm.asc(reviewStates.dueAt)])
      ..limit(limit);

    final rows = await query.get();
    return rows.map(_mapJoinedRow).toList();
  }

  Stream<int> watchDueReviewCount(DateTime Function() nowFn) {
    return select(reviewStates).watch().map((rows) {
      final cutoff = nowFn();
      return rows.where((r) => !r.dueAt.isAfter(cutoff)).length;
    });
  }

  Future<void> addVocabEntryWithInitialReview({
    required VocabEntriesCompanion entry,
    required ReviewStatesCompanion initialReview,
  }) {
    return transaction(() async {
      await into(vocabEntries).insert(entry);
      await into(reviewStates).insert(initialReview);
    });
  }

  Future<void> updateContextSense({
    required String vocabId,
    required String contextSense,
  }) {
    return (update(vocabEntries)..where((t) => t.id.equals(vocabId))).write(
      VocabEntriesCompanion(contextSense: Value<String>(contextSense)),
    );
  }

  Future<void> upsertReviewState(ReviewStatesCompanion state) {
    return into(reviewStates).insertOnConflictUpdate(state);
  }

  Future<void> deleteVocabEntry(String vocabId) {
    return transaction(() async {
      await (delete(reviewStates)..where((t) => t.vocabId.equals(vocabId)))
          .go();
      await (delete(vocabEntries)..where((t) => t.id.equals(vocabId))).go();
    });
  }

  // AI Cache
  Future<String?> getCachedAiResponse(String key) async {
    final row = await (select(aiCache)..where((t) => t.key.equals(key)))
        .getSingleOrNull();
    return row?.value;
  }

  Future<void> putCachedAiResponse({
    required String key,
    required String jsonValue,
    required DateTime createdAt,
  }) {
    return into(aiCache).insertOnConflictUpdate(
      AiCacheCompanion.insert(
        key: key,
        value: jsonValue,
        createdAt: createdAt,
      ),
    );
  }

  VocabWithSource _mapJoinedRow(TypedResult row) {
    final entry = row.readTable(vocabEntries);
    final book = row.readTableOrNull(books);
    final review = row.readTableOrNull(reviewStates);
    return VocabWithSource(
      entry: entry,
      bookTitle: book?.title ?? LingferStrings.deletedBookPlaceholder,
      bookExists: book != null,
      reviewState: review,
    );
  }
}
