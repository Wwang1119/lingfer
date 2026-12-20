import 'package:drift/drift.dart';

import '../../app/strings.dart';
import 'app_database.dart';
import 'tables.dart';
import 'vocab_with_source.dart';

export 'vocab_contexts_ops.dart';
export 'vocab_with_source.dart';

part 'vocab_dao.g.dart';

@DriftAccessor(
  tables: <Type>[
    KnownWords,
    VocabEntries,
    VocabContexts,
    ReviewStates,
    AiCache,
    Books,
    Paragraphs,
  ],
)
class VocabDao extends DatabaseAccessor<AppDatabase> with _$VocabDaoMixin {
  VocabDao(super.db);

  Stream<Set<String>> watchKnownLemmas() {
    return select(knownWords)
        .watch()
        .map((rows) => rows.map((r) => r.lemma).toSet());
  }

  Future<Set<String>> getKnownLemmas() async {
    final rows = await select(knownWords).get();
    return rows.map((r) => r.lemma).toSet();
  }

  /// Marks [lemma] as known; if [lemma] exists in `vocab_entries`, also
  /// transitions its status to `mastered` (`A2` concept unification).
  Future<void> markWordKnown(String lemma, DateTime markedAt) {
    final normalized = lemma.toLowerCase().trim();
    return transaction(() async {
      await into(knownWords).insertOnConflictUpdate(
        KnownWordsCompanion.insert(lemma: normalized, markedAt: markedAt),
      );
      await (update(vocabEntries)..where((t) => t.lemma.equals(normalized)))
          .write(
        VocabEntriesCompanion(
          status: const Value<String>(VocabStatus.mastered),
          masteredAt: Value<DateTime?>(markedAt),
        ),
      );
    });
  }

  Future<void> unmarkWordKnown(String lemma) {
    return (delete(knownWords)
          ..where((t) => t.lemma.equals(lemma.toLowerCase().trim())))
        .go();
  }

  /// Moves a mastered vocab entry back to `learning`, removing it from
  /// `known_words` and scheduling it due for review (`A2` & `A3`).
  Future<void> relearnVocab({
    required String vocabId,
    required String lemma,
    required DateTime dueAt,
  }) {
    final normalized = lemma.toLowerCase().trim();
    return transaction(() async {
      await (delete(knownWords)..where((t) => t.lemma.equals(normalized))).go();
      await (update(vocabEntries)..where((t) => t.id.equals(vocabId))).write(
        const VocabEntriesCompanion(
          status: Value<String>(VocabStatus.learning),
          masteredAt: Value<DateTime?>(null),
        ),
      );
      await (update(reviewStates)..where((t) => t.vocabId.equals(vocabId)))
          .write(
        ReviewStatesCompanion(
          repetitions: const Value<int>(0),
          intervalDays: const Value<int>(0),
          dueAt: Value<DateTime>(dueAt),
        ),
      );
    });
  }

  /// Only `learning` vocab entries emit revisit dotted underlines (`A2`).
  Stream<Set<String>> watchVocabLemmas() {
    return (select(vocabEntries)
          ..where((t) => t.status.equals(VocabStatus.learning)))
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

  Future<String?> getBookTitleById(String bookId) async {
    if (bookId.trim().isEmpty) return null;
    final row = await (select(books)..where((t) => t.id.equals(bookId)))
        .getSingleOrNull();
    return row?.title;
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
    if (row == null) return null;
    final hydrated = await _hydrateWithContexts(<TypedResult>[row]);
    return hydrated.first;
  }

  Future<VocabWithSource?> getVocabWithSourceById(String vocabId) async {
    final query = select(vocabEntries).join(<Join<HasResultSet, dynamic>>[
      leftOuterJoin(books, books.id.equalsExp(vocabEntries.bookId)),
      leftOuterJoin(
        reviewStates,
        reviewStates.vocabId.equalsExp(vocabEntries.id),
      ),
    ])
      ..where(vocabEntries.id.equals(vocabId))
      ..limit(1);

    final row = await query.getSingleOrNull();
    if (row == null) return null;
    final hydrated = await _hydrateWithContexts(<TypedResult>[row]);
    return hydrated.first;
  }

  Stream<List<VocabWithSource>> watchAllVocabWithSource() {
    return customSelect(
      'SELECT 1',
      readsFrom: <TableInfo<Table, Object?>>{
        vocabEntries,
        vocabContexts,
        reviewStates,
        books,
      },
    ).watch().asyncMap((_) => getAllVocabWithSource());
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
    return _hydrateWithContexts(rows);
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
      ..where(
        vocabEntries.status.equals(VocabStatus.learning) &
            reviewStates.dueAt.isSmallerOrEqualValue(asOf),
      )
      ..orderBy(<OrderingTerm>[OrderingTerm.asc(reviewStates.dueAt)])
      ..limit(limit);

    final rows = await query.get();
    return _hydrateWithContexts(rows);
  }

  Stream<int> watchDueReviewCount(DateTime Function() nowFn) {
    final query = select(vocabEntries).join(<Join<HasResultSet, dynamic>>[
      innerJoin(
        reviewStates,
        reviewStates.vocabId.equalsExp(vocabEntries.id),
      ),
    ])
      ..where(vocabEntries.status.equals(VocabStatus.learning));

    return query.watch().map((rows) {
      final cutoff = nowFn();
      return rows
          .where((r) => !r.readTable(reviewStates).dueAt.isAfter(cutoff))
          .length;
    });
  }

  Future<void> addVocabEntryWithInitialReview({
    required VocabEntriesCompanion entry,
    required ReviewStatesCompanion initialReview,
    VocabContextsCompanion? initialContext,
  }) {
    return transaction(() async {
      final lemma = entry.lemma.value.toLowerCase().trim();
      await (delete(knownWords)..where((t) => t.lemma.equals(lemma))).go();
      await into(vocabEntries).insert(entry);
      await into(reviewStates).insert(initialReview);

      if (initialContext != null) {
        await into(vocabContexts).insert(initialContext);
      } else {
        final sent = entry.sentence.present ? entry.sentence.value.trim() : '';
        final bId = entry.bookId.present ? entry.bookId.value.trim() : '';
        final pId =
            entry.paragraphId.present ? entry.paragraphId.value.trim() : '';
        if (sent.isNotEmpty || bId.isNotEmpty || pId.isNotEmpty) {
          final snapTitle = (await getBookTitleById(bId)) ?? '';
          final ctxSense =
              entry.contextSense.present ? entry.contextSense.value.trim() : '';
          final src = entry.senseSource.present
              ? entry.senseSource.value
              : (ctxSense.isNotEmpty
                  ? VocabSenseSource.ai
                  : VocabSenseSource.dictionary);
          await into(vocabContexts).insert(
            VocabContextsCompanion.insert(
              id: 'ctx_${entry.id.value}',
              vocabId: entry.id.value,
              surface: entry.surface.value,
              sentence: sent,
              bookId: bId,
              bookTitleSnapshot: Value<String>(snapTitle),
              paragraphId: pId,
              contextSense: ctxSense,
              senseSource: Value<String>(src),
              isPrimary: const Value<bool>(true),
              createdAt: entry.createdAt.value,
            ),
          );
        }
      }
    });
  }

  Future<void> updateContextSense({
    required String vocabId,
    required String contextSense,
    String senseSource = VocabSenseSource.ai,
  }) {
    return transaction(() async {
      await (update(vocabEntries)..where((t) => t.id.equals(vocabId))).write(
        VocabEntriesCompanion(
          contextSense: Value<String>(contextSense),
          senseSource: Value<String>(senseSource),
        ),
      );
      await (update(vocabContexts)
            ..where(
              (t) => t.vocabId.equals(vocabId) & t.isPrimary.equals(true),
            ))
          .write(
        VocabContextsCompanion(
          contextSense: Value<String>(contextSense),
          senseSource: Value<String>(senseSource),
        ),
      );
    });
  }

  Future<void> updateVocabSentence({
    required String vocabId,
    required String sentence,
  }) {
    return transaction(() async {
      await (update(vocabEntries)..where((t) => t.id.equals(vocabId))).write(
        VocabEntriesCompanion(sentence: Value<String>(sentence)),
      );
      await (update(vocabContexts)
            ..where(
              (t) => t.vocabId.equals(vocabId) & t.isPrimary.equals(true),
            ))
          .write(
        VocabContextsCompanion(sentence: Value<String>(sentence)),
      );
    });
  }

  Future<String?> getParagraphTextById(String paragraphId) async {
    if (paragraphId.trim().isEmpty) return null;
    final row = await (select(paragraphs)
          ..where((t) => t.id.equals(paragraphId)))
        .getSingleOrNull();
    return row?.content;
  }

  Future<void> upsertReviewState(ReviewStatesCompanion state) {
    return into(reviewStates).insertOnConflictUpdate(state);
  }

  Future<void> deleteVocabEntry(String vocabId) {
    return transaction(() async {
      await (delete(vocabContexts)..where((t) => t.vocabId.equals(vocabId)))
          .go();
      await (delete(reviewStates)..where((t) => t.vocabId.equals(vocabId)))
          .go();
      await (delete(vocabEntries)..where((t) => t.id.equals(vocabId))).go();
    });
  }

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

  Future<List<VocabWithSource>> _hydrateWithContexts(
    List<TypedResult> rows,
  ) async {
    if (rows.isEmpty) return const <VocabWithSource>[];
    final ids = rows.map((r) => r.readTable(vocabEntries).id).toList();
    final ctxRows = await (select(vocabContexts)
          ..where((t) => t.vocabId.isIn(ids))
          ..orderBy(<OrderingTerm Function(VocabContexts)>[
            (t) => OrderingTerm.desc(t.isPrimary),
            (t) => OrderingTerm.asc(t.createdAt),
          ]))
        .get();
    final allBooks = await select(books).get();
    final liveTitles = <String, String>{
      for (final b in allBooks) b.id: b.title,
    };

    final byVocab = <String, List<VocabContext>>{};
    for (final c in ctxRows) {
      byVocab.putIfAbsent(c.vocabId, () => <VocabContext>[]).add(c);
    }

    return rows.map((row) {
      final entry = row.readTable(vocabEntries);
      final book = row.readTableOrNull(books);
      final review = row.readTableOrNull(reviewStates);
      final ctxs = byVocab[entry.id] ?? const <VocabContext>[];
      return VocabWithSource(
        entry: entry,
        bookTitle: book?.title ?? LingferStrings.deletedBookPlaceholder,
        bookExists: book != null,
        reviewState: review,
        contexts: List<VocabContext>.unmodifiable(ctxs),
        liveBookTitlesById: liveTitles,
      );
    }).toList(growable: false);
  }
}
