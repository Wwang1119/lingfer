import 'package:drift/drift.dart';

import '../../app/strings.dart';
import 'app_database.dart';
import 'tables.dart';
import 'vocab_dao.dart';

class VocabEditConflict implements Exception {
  const VocabEditConflict();
}

/// Multi-context operations on [VocabDao] (`L1.2`–`L1.4`):
/// - Attach additional usage sentences without duplicating lemma cards;
/// - Promote primary example sentence (`挑主例句`);
/// - Edit surface word, lemma, sentence, or user-revised contextual meaning;
/// - Delete individual example sentences while keeping word-meaning review working
///   even after deleting the last sentence (`删除最后一条例句后仍可用词义复习`);
/// - Relink missing/re-imported source books reliably;
/// - Query review batches by source book (`按来源`).
extension VocabContextsOps on VocabDao {
  Future<List<VocabContext>> getContextsForVocab(String vocabId) {
    return (select(vocabContexts)
          ..where((t) => t.vocabId.equals(vocabId))
          ..orderBy(<OrderingTerm Function(VocabContexts)>[
            (t) => OrderingTerm.desc(t.isPrimary),
            (t) => OrderingTerm.asc(t.createdAt),
          ]))
        .get();
  }

  Future<void> insertVocabContext({
    required VocabContextsCompanion contextCompanion,
    bool makePrimary = false,
  }) {
    return transaction(() async {
      final vId = contextCompanion.vocabId.value;
      if (makePrimary) {
        await (update(vocabContexts)..where((t) => t.vocabId.equals(vId)))
            .write(const VocabContextsCompanion(isPrimary: Value<bool>(false)));
      }
      await into(
        vocabContexts,
      ).insert(contextCompanion.copyWith(isPrimary: Value<bool>(makePrimary)));
      if (makePrimary) {
        await _syncPrimaryContextToEntry(vId);
      }
      await attachedDatabase.learningChanges?.examplesChanged(vId);
    });
  }

  Future<void> setPrimaryVocabContext({
    required String vocabId,
    required String contextId,
  }) {
    return transaction(() async {
      final target =
          await (select(vocabContexts)..where(
                (t) => t.id.equals(contextId) & t.vocabId.equals(vocabId),
              ))
              .getSingleOrNull();
      if (target == null) return;
      await (update(vocabContexts)..where((t) => t.vocabId.equals(vocabId)))
          .write(const VocabContextsCompanion(isPrimary: Value<bool>(false)));
      await (update(vocabContexts)..where((t) => t.id.equals(contextId))).write(
        const VocabContextsCompanion(isPrimary: Value<bool>(true)),
      );
      await _syncPrimaryContextToEntry(vocabId);
    });
  }

  Future<void> updateVocabContextAndWord({
    required String vocabId,
    String? contextId,
    String? nextLemma,
    String? nextDictSense,
    required String surface,
    required String sentence,
    required String contextSense,
    required String senseSource,
  }) {
    return transaction(() async {
      final cleanLemma = nextLemma?.trim().toLowerCase();
      final previous = await getVocabWithSourceById(vocabId);
      if (previous == null) throw const VocabEditConflict();
      final oldLemma = previous.entry.lemma;
      if (cleanLemma != null &&
          cleanLemma.isNotEmpty &&
          cleanLemma != oldLemma) {
        final targetWord = await getVocabByLemma(cleanLemma);
        final known = await (select(
          knownWords,
        )..where((row) => row.lemma.equals(cleanLemma))).getSingleOrNull();
        if (targetWord != null || known != null) {
          throw const VocabEditConflict();
        }
        await (update(knownWords)..where((row) => row.lemma.equals(oldLemma)))
            .write(KnownWordsCompanion(lemma: Value(cleanLemma)));
        final profile = previous.profile;
        if (profile != null) {
          await (delete(vocabProfiles)..where(
                (row) =>
                    row.profileId.equals('local') &
                    row.language.equals('en') &
                    row.lemma.equals(oldLemma),
              ))
              .go();
          await into(vocabProfiles).insertOnConflictUpdate(
            profile
                .copyWith(
                  lemma: cleanLemma,
                  surface: surface.trim(),
                  revision: profile.revision + 1,
                )
                .toCompanion(false),
          );
        }
      }
      if (contextId != null && contextId.isNotEmpty) {
        if (!previous.contexts.any((ctx) => ctx.id == contextId)) {
          throw const VocabEditConflict();
        }
        await (update(
              vocabContexts,
            )..where((t) => t.id.equals(contextId) & t.vocabId.equals(vocabId)))
            .write(
              VocabContextsCompanion(
                surface: Value<String>(surface.trim()),
                sentence: Value<String>(sentence.trim()),
                contextSense: Value<String>(contextSense.trim()),
                senseSource: Value<String>(senseSource),
              ),
            );
      }
      if (cleanLemma != null && cleanLemma.isNotEmpty) {
        await (update(vocabEntries)..where((t) => t.id.equals(vocabId))).write(
          VocabEntriesCompanion(
            lemma: Value<String>(cleanLemma),
            dictSense: nextDictSense != null
                ? Value<String>(nextDictSense)
                : const Value<String>.absent(),
          ),
        );
      }
      final remaining = await getContextsForVocab(vocabId);
      if (remaining.isNotEmpty) {
        await _syncPrimaryContextToEntry(vocabId);
      } else {
        await (update(vocabEntries)..where((t) => t.id.equals(vocabId))).write(
          VocabEntriesCompanion(
            surface: Value<String>(surface.trim()),
            sentence: Value<String>(sentence.trim()),
            contextSense: Value<String>(contextSense.trim()),
            senseSource: Value<String>(senseSource),
          ),
        );
      }
      if (cleanLemma != null &&
          cleanLemma.isNotEmpty &&
          cleanLemma != oldLemma) {
        await attachedDatabase.learningChanges?.wordChanged(
          oldLemma,
          WordChange.save,
        );
        await attachedDatabase.learningChanges?.wordChanged(
          cleanLemma,
          WordChange.save,
        );
      }
      await attachedDatabase.learningChanges?.examplesChanged(vocabId);
    });
  }

  Future<void> updateSingleContextSense({
    required String vocabId,
    required String contextId,
    required String contextSense,
    required String senseSource,
  }) {
    return transaction(() async {
      final row = await (select(
        vocabContexts,
      )..where((t) => t.id.equals(contextId))).getSingleOrNull();
      if (row == null ||
          row.vocabId != vocabId ||
          row.senseSource == VocabSenseSource.user) {
        return;
      }
      await (update(vocabContexts)..where((t) => t.id.equals(contextId))).write(
        VocabContextsCompanion(
          contextSense: Value<String>(contextSense.trim()),
          senseSource: Value<String>(senseSource),
        ),
      );
      if (row.isPrimary) {
        await _syncPrimaryContextToEntry(vocabId);
      }
      await attachedDatabase.learningChanges?.examplesChanged(vocabId);
    });
  }

  Future<void> relinkVocabContextSource({
    required String vocabId,
    String? contextId,
    required String bookId,
    required String bookTitleSnapshot,
    required String paragraphId,
  }) {
    return transaction(() async {
      if (contextId != null && contextId.isNotEmpty) {
        await (update(
              vocabContexts,
            )..where((t) => t.id.equals(contextId) & t.vocabId.equals(vocabId)))
            .write(
              VocabContextsCompanion(
                bookId: Value<String>(bookId),
                bookTitleSnapshot: Value<String>(bookTitleSnapshot),
                paragraphId: Value<String>(paragraphId),
              ),
            );
        await _syncPrimaryContextToEntry(vocabId);
      } else {
        await (update(vocabEntries)..where((t) => t.id.equals(vocabId))).write(
          VocabEntriesCompanion(
            bookId: Value<String>(bookId),
            paragraphId: Value<String>(paragraphId),
          ),
        );
      }
      await attachedDatabase.learningChanges?.examplesChanged(vocabId);
    });
  }

  /// Deletes a single example context (`删除单条例句`).
  /// If it was the last example sentence, clears `entry.sentence` & location
  /// while keeping `entry.dictSense` / `entry.contextSense` & `reviewStates` so
  /// the word remains reviewable by meaning (`删除最后一条例句后仍可用词义复习`).
  Future<void> deleteVocabContext({
    required String vocabId,
    required String contextId,
  }) {
    return transaction(() async {
      await (delete(
        vocabContexts,
      )..where((t) => t.id.equals(contextId) & t.vocabId.equals(vocabId))).go();
      final remaining = await getContextsForVocab(vocabId);
      if (remaining.isEmpty) {
        await (update(vocabEntries)..where((t) => t.id.equals(vocabId))).write(
          const VocabEntriesCompanion(
            sentence: Value<String>(''),
            bookId: Value<String>(''),
            paragraphId: Value<String>(''),
          ),
        );
        await attachedDatabase.learningChanges?.examplesChanged(vocabId);
        return;
      }
      if (!remaining.any((c) => c.isPrimary)) {
        await (update(vocabContexts)
              ..where((t) => t.id.equals(remaining.first.id)))
            .write(const VocabContextsCompanion(isPrimary: Value<bool>(true)));
      }
      await _syncPrimaryContextToEntry(vocabId);
      await attachedDatabase.learningChanges?.examplesChanged(vocabId);
    });
  }

  /// Loads `learning` review candidates matching [sourceKey] (bookId or
  /// `title:<snapshot>`), ordered with due items first (`L1.3 按来源`).
  Future<List<VocabWithSource>> getReviewsBySource({
    required String sourceKey,
    required DateTime asOf,
    int limit = 30,
  }) async {
    if (limit <= 0 || sourceKey.trim().isEmpty) return [];
    // Select a bounded batch before loading book titles, profiles and examples.
    // An entry's old book ID is a fallback only in the absence of linked contexts.
    return transaction(() async {
      final ids = await customSelect(
        """
        SELECT v.id FROM vocab_entries v
        LEFT JOIN review_states r ON r.vocab_id = v.id
        WHERE v.status = 'learning' AND (
          EXISTS (SELECT 1 FROM vocab_contexts c WHERE c.vocab_id = v.id AND
            (TRIM(c.book_id) = ? OR (TRIM(c.book_id) = '' AND TRIM(c.book_title_snapshot) != ''
              AND 'title:' || TRIM(c.book_title_snapshot) = ?)))
          OR (TRIM(v.book_id) = ? AND NOT EXISTS
            (SELECT 1 FROM vocab_contexts c WHERE c.vocab_id = v.id AND
              (TRIM(c.book_id) != '' OR TRIM(c.book_title_snapshot) != '')))
        )
        ORDER BY CASE WHEN r.due_at IS NULL OR r.due_at <= ? THEN 0 ELSE 1 END,
          COALESCE(r.due_at, v.created_at), v.id
        LIMIT ?
      """,
        variables: [
          for (var i = 0; i < 3; i++) Variable.withString(sourceKey.trim()),
          Variable.withDateTime(asOf),
          Variable.withInt(limit),
        ],
      ).map((row) => row.read<String>('id')).get();
      if (ids.isEmpty) return [];
      final items = <String, VocabWithSource>{};
      for (var i = 0; i < ids.length; i += 400) {
        final query = select(vocabEntries).join([
          leftOuterJoin(books, books.id.equalsExp(vocabEntries.bookId)),
          leftOuterJoin(
            reviewStates,
            reviewStates.vocabId.equalsExp(vocabEntries.id),
          ),
        ])..where(vocabEntries.id.isIn(ids.skip(i).take(400)));
        for (final item in await hydrateVocabWithContextsAndProfiles(
          await query.get(),
        )) {
          items[item.entry.id] = item;
        }
      }
      return [
        for (final id in ids)
          if (items.containsKey(id)) items[id]!,
      ];
    });
  }

  Future<void> _syncPrimaryContextToEntry(String vocabId) async {
    final ctxs = await getContextsForVocab(vocabId);
    if (ctxs.isEmpty) return;
    final primary = ctxs.firstWhere(
      (c) => c.isPrimary,
      orElse: () => ctxs.first,
    );
    await (update(vocabEntries)..where((t) => t.id.equals(vocabId))).write(
      VocabEntriesCompanion(
        surface: Value<String>(primary.surface),
        sentence: Value<String>(primary.sentence),
        bookId: Value<String>(primary.bookId),
        paragraphId: Value<String>(primary.paragraphId),
        contextSense: Value(primary.contextSense),
        senseSource: Value(primary.senseSource),
      ),
    );
  }

  Future<List<VocabWithSource>> hydrateVocabWithContextsAndProfiles(
    List<TypedResult> rows,
  ) async {
    if (rows.isEmpty) return const <VocabWithSource>[];
    // Keep bind parameter counts below older Android SQLite limits.
    if (rows.length > 400) {
      final hydrated = <VocabWithSource>[];
      for (var i = 0; i < rows.length; i += 400) {
        hydrated.addAll(
          await hydrateVocabWithContextsAndProfiles(
            rows.skip(i).take(400).toList(),
          ),
        );
      }
      return hydrated;
    }
    final ids = rows.map((r) => r.readTable(vocabEntries).id).toList();
    final lemmas = rows
        .map((r) => r.readTable(vocabEntries).lemma.toLowerCase().trim())
        .toSet()
        .toList();
    final ctxRows =
        await (select(vocabContexts)
              ..where((t) => t.vocabId.isIn(ids))
              ..orderBy(<OrderingTerm Function(VocabContexts)>[
                (t) => OrderingTerm.desc(t.isPrimary),
                (t) => OrderingTerm.asc(t.createdAt),
              ]))
            .get();
    final profRows =
        await (select(vocabProfiles)..where(
              (t) =>
                  t.profileId.equals('local') &
                  t.language.equals('en') &
                  t.lemma.isIn(lemmas),
            ))
            .get();
    final profByLemma = <String, VocabProfile>{
      for (final p in profRows) p.lemma: p,
    };
    final liveTitles = <String, String>{};
    final bookIds = ctxRows
        .map((c) => c.bookId)
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();
    for (var i = 0; i < bookIds.length; i += 400) {
      final titles =
          await (selectOnly(books)
                ..addColumns([books.id, books.title])
                ..where(books.id.isIn(bookIds.skip(i).take(400))))
              .get();
      for (final title in titles) {
        liveTitles[title.read(books.id)!] = title.read(books.title)!;
      }
    }
    final byVocab = <String, List<VocabContext>>{};
    for (final c in ctxRows) {
      byVocab.putIfAbsent(c.vocabId, () => <VocabContext>[]).add(c);
    }

    return rows
        .map((row) {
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
            profile: profByLemma[entry.lemma.toLowerCase().trim()],
          );
        })
        .toList(growable: false);
  }
}
