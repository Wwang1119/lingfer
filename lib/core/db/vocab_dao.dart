import 'package:drift/drift.dart';

import 'app_database.dart';
import 'tables.dart';
import 'vocab_contexts_ops.dart';
import 'vocab_profile_ops.dart';
import 'vocab_with_source.dart';

export 'vocab_contexts_ops.dart';
export 'vocab_profile_ops.dart';
export 'vocab_window_batch_ops.dart';
export 'vocab_with_source.dart';

part 'vocab_dao.g.dart';

@DriftAccessor(
  tables: <Type>[
    KnownWords,
    VocabEntries,
    VocabContexts,
    VocabProfiles,
    ReviewStates,
    AiCache,
    Books,
    Paragraphs,
  ],
)
class VocabDao extends DatabaseAccessor<AppDatabase> with _$VocabDaoMixin {
  VocabDao(super.db);

  Stream<Set<String>> watchKnownLemmas() {
    return select(
      knownWords,
    ).watch().map((rows) => rows.map((r) => r.lemma).toSet());
  }

  Future<Set<String>> getKnownLemmas() async {
    final rows = await select(knownWords).get();
    return rows.map((r) => r.lemma).toSet();
  }

  /// Marks [lemma] as known; transitions any matching `vocab_entries` row to
  /// `mastered` and records provenance (`manual` vs `algorithm`) in [VocabProfiles] (`L2`).
  Future<void> markWordKnown(
    String lemma,
    DateTime markedAt, {
    String source = VocabStateSource.manual,
    String surface = '',
    String bookId = '',
    String bookTitle = '',
  }) => performMarkWordKnown(
    lemma,
    markedAt,
    source: source,
    surface: surface,
    bookId: bookId,
    bookTitle: bookTitle,
  );

  /// Reverses a manual `我认识` decision (`L2`: `「认识」可以撤销`).
  Future<void> unmarkWordKnown(String lemma, {DateTime? now}) =>
      performUnmarkWordKnown(lemma, now: now);

  /// Moves a mastered vocab entry back to `learning`, removing it from
  /// `known_words` and restoring reading prompts (`L2`: `「重新学习」能恢复提示`).
  Future<void> relearnVocab({
    required String vocabId,
    required String lemma,
    required DateTime dueAt,
    DateTime? updatedAt,
  }) => performRelearnVocab(
    vocabId: vocabId,
    lemma: lemma,
    dueAt: dueAt,
    updatedAt: updatedAt,
  );

  /// Only `learning` vocab entries emit revisit dotted underlines (`A2`).
  Stream<Set<String>> watchVocabLemmas() {
    final learned = selectOnly(vocabEntries)
      ..addColumns([vocabEntries.lemma])
      ..where(vocabEntries.status.equals(VocabStatus.learning));
    return learned.watch().map(
      (rows) => rows.map((r) => r.read(vocabEntries.lemma)!).toSet(),
    );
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
    final row = await (select(
      books,
    )..where((t) => t.id.equals(bookId))).getSingleOrNull();
    return row?.title;
  }

  Future<VocabWithSource?> getVocabWithSourceByLemma(String lemma) async {
    final query =
        select(vocabEntries).join(<Join<HasResultSet, dynamic>>[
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
    final query =
        select(vocabEntries).join(<Join<HasResultSet, dynamic>>[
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
        vocabProfiles,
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
    ])..orderBy(<OrderingTerm>[OrderingTerm.desc(vocabEntries.createdAt)]);

    final rows = await query.get();
    return _hydrateWithContexts(rows);
  }

  Future<List<VocabWithSource>> getDueReviews({
    required DateTime asOf,
    int limit = 20,
  }) async {
    final query =
        select(vocabEntries).join(<Join<HasResultSet, dynamic>>[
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

  /// The badge needs two scalars. Avoid materializing private example text or
  /// one review object per card on every write.
  Stream<({int count, DateTime? next})> watchReviewSchedule(DateTime asOf) {
    final due = reviewStates.dueAt;
    final count = reviewStates.vocabId.count(
      filter: due.isSmallerOrEqualValue(asOf),
    );
    final next = due.min(filter: due.isBiggerThanValue(asOf));
    final query = selectOnly(reviewStates)
      ..join([
        innerJoin(
          vocabEntries,
          reviewStates.vocabId.equalsExp(vocabEntries.id),
          useColumns: false,
        ),
      ])
      ..addColumns([count, next])
      ..where(vocabEntries.status.equals(VocabStatus.learning));
    return query.watchSingle().map(
      (row) => (count: row.read(count) ?? 0, next: row.read(next)),
    );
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
        final pId = entry.paragraphId.present
            ? entry.paragraphId.value.trim()
            : '';
        if (sent.isNotEmpty || bId.isNotEmpty || pId.isNotEmpty) {
          final snapTitle = (await getBookTitleById(bId)) ?? '';
          final ctxSense = entry.contextSense.present
              ? entry.contextSense.value.trim()
              : '';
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
      final bId = entry.bookId.present ? entry.bookId.value.trim() : '';
      final snapTitle = (await getBookTitleById(bId)) ?? '';
      await syncProfileLifecycle(
        lemma: lemma,
        surface: entry.surface.value,
        legacyVocabId: entry.id.value,
        bookId: bId,
        bookTitle: snapTitle,
        userState: VocabProfileUserState.saved,
        lastAction: VocabProfileAction.save,
        stateSource: VocabStateSource.manual,
        updatedAt: entry.createdAt.value,
      );
      await attachedDatabase.learningChanges?.wordChanged(
        lemma,
        WordChange.save,
      );
      await attachedDatabase.learningChanges?.examplesChanged(entry.id.value);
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
      await (update(
            vocabContexts,
          )..where((t) => t.vocabId.equals(vocabId) & t.isPrimary.equals(true)))
          .write(
            VocabContextsCompanion(
              contextSense: Value<String>(contextSense),
              senseSource: Value<String>(senseSource),
            ),
          );
      await attachedDatabase.learningChanges?.examplesChanged(vocabId);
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
      await (update(
            vocabContexts,
          )..where((t) => t.vocabId.equals(vocabId) & t.isPrimary.equals(true)))
          .write(VocabContextsCompanion(sentence: Value<String>(sentence)));
      await attachedDatabase.learningChanges?.examplesChanged(vocabId);
    });
  }

  Future<String?> getParagraphTextById(String paragraphId) async {
    if (paragraphId.trim().isEmpty) return null;
    final row = await (select(
      paragraphs,
    )..where((t) => t.id.equals(paragraphId))).getSingleOrNull();
    return row?.content;
  }

  Future<void> upsertReviewState(ReviewStatesCompanion state) {
    return into(reviewStates).insertOnConflictUpdate(state);
  }

  Future<void> deleteVocabEntry(String vocabId) {
    return transaction(() async {
      final sink = attachedDatabase.learningChanges;
      final previous = await (select(
        vocabEntries,
      )..where((t) => t.id.equals(vocabId))).getSingleOrNull();
      if (previous == null) return;
      final lemma = previous.lemma.toLowerCase().trim();
      await (delete(
        vocabContexts,
      )..where((t) => t.vocabId.equals(vocabId))).go();
      await (delete(
        reviewStates,
      )..where((t) => t.vocabId.equals(vocabId))).go();
      await (delete(vocabEntries)..where((t) => t.id.equals(vocabId))).go();
      final known = await (select(
        knownWords,
      )..where((t) => t.lemma.equals(lemma))).getSingleOrNull();
      final profile = await getVocabProfile(lemma);
      if (profile != null) {
        await (update(vocabProfiles)..where(
              (t) =>
                  t.profileId.equals('local') &
                  t.language.equals('en') &
                  t.lemma.equals(lemma),
            ))
            .write(
              VocabProfilesCompanion(
                userState: Value(
                  known == null
                      ? VocabProfileUserState.none
                      : VocabProfileUserState.known,
                ),
                lastAction: const Value(VocabProfileAction.removeCard),
                legacyVocabId: const Value(null),
                stateUpdatedAt: Value(DateTime.now()),
                lastReviewOutcome: const Value(VocabReviewOutcome.none),
                lastReviewedAt: const Value(null),
                recentFirstAttemptLapses: const Value(0),
                revision: Value(profile.revision + 1),
              ),
            );
      }
      await sink?.wordChanged(lemma, WordChange.save);
      await sink?.examplesChanged(vocabId);
    });
  }

  Future<String?> getCachedAiResponse(String key) async {
    final row = await (select(
      aiCache,
    )..where((t) => t.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  Future<void> putCachedAiResponse({
    required String key,
    required String jsonValue,
    required DateTime createdAt,
  }) {
    return into(aiCache).insertOnConflictUpdate(
      AiCacheCompanion.insert(key: key, value: jsonValue, createdAt: createdAt),
    );
  }

  Future<List<VocabWithSource>> _hydrateWithContexts(List<TypedResult> rows) =>
      hydrateVocabWithContextsAndProfiles(rows);
}
