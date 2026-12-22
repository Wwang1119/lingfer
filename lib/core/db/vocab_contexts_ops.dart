import 'package:drift/drift.dart';

import '../../app/strings.dart';
import 'app_database.dart';
import 'tables.dart';
import 'vocab_dao.dart';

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
      await into(vocabContexts).insert(
        contextCompanion.copyWith(isPrimary: Value<bool>(makePrimary)),
      );
      if (makePrimary) {
        await _syncPrimaryContextToEntry(vId);
      }
    });
  }

  Future<void> setPrimaryVocabContext({
    required String vocabId,
    required String contextId,
  }) {
    return transaction(() async {
      final target = await (select(vocabContexts)
            ..where(
              (t) => t.id.equals(contextId) & t.vocabId.equals(vocabId),
            ))
          .getSingleOrNull();
      if (target == null) return;
      await (update(vocabContexts)..where((t) => t.vocabId.equals(vocabId)))
          .write(const VocabContextsCompanion(isPrimary: Value<bool>(false)));
      await (update(vocabContexts)..where((t) => t.id.equals(contextId)))
          .write(const VocabContextsCompanion(isPrimary: Value<bool>(true)));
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
      if (contextId != null && contextId.isNotEmpty) {
        await (update(vocabContexts)..where((t) => t.id.equals(contextId)))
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
    });
  }

  Future<void> updateSingleContextSense({
    required String vocabId,
    required String contextId,
    required String contextSense,
    required String senseSource,
  }) {
    return transaction(() async {
      final row = await (select(vocabContexts)
            ..where((t) => t.id.equals(contextId)))
          .getSingleOrNull();
      if (row == null || row.senseSource == VocabSenseSource.user) {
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
        await (update(vocabContexts)..where((t) => t.id.equals(contextId)))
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
      await (delete(vocabContexts)
            ..where(
              (t) => t.id.equals(contextId) & t.vocabId.equals(vocabId),
            ))
          .go();
      final remaining = await getContextsForVocab(vocabId);
      if (remaining.isEmpty) {
        await (update(vocabEntries)..where((t) => t.id.equals(vocabId))).write(
          const VocabEntriesCompanion(
            sentence: Value<String>(''),
            bookId: Value<String>(''),
            paragraphId: Value<String>(''),
          ),
        );
        return;
      }
      if (!remaining.any((c) => c.isPrimary)) {
        await (update(vocabContexts)
              ..where((t) => t.id.equals(remaining.first.id)))
            .write(const VocabContextsCompanion(isPrimary: Value<bool>(true)));
      }
      await _syncPrimaryContextToEntry(vocabId);
    });
  }

  /// Loads `learning` review candidates matching [sourceKey] (bookId or
  /// `title:<snapshot>`), ordered with due items first (`L1.3 按来源`).
  Future<List<VocabWithSource>> getReviewsBySource({
    required String sourceKey,
    required DateTime asOf,
    int limit = 30,
  }) async {
    final all = await getAllVocabWithSource();
    final filtered = all
        .where(
          (v) => !v.isMastered && v.allSourceKeys.contains(sourceKey),
        )
        .toList();
    filtered.sort((a, b) {
      final aDue = a.reviewState == null || !a.reviewState!.dueAt.isAfter(asOf);
      final bDue = b.reviewState == null || !b.reviewState!.dueAt.isAfter(asOf);
      if (aDue != bDue) return aDue ? -1 : 1;
      final aTime = a.reviewState?.dueAt ?? a.entry.createdAt;
      final bTime = b.reviewState?.dueAt ?? b.entry.createdAt;
      return aTime.compareTo(bTime);
    });
    return filtered.take(limit).toList(growable: false);
  }

  Future<void> _syncPrimaryContextToEntry(String vocabId) async {
    final ctxs = await getContextsForVocab(vocabId);
    if (ctxs.isEmpty) return;
    final primary = ctxs.firstWhere((c) => c.isPrimary, orElse: () => ctxs.first);
    await (update(vocabEntries)..where((t) => t.id.equals(vocabId))).write(
      VocabEntriesCompanion(
        surface: Value<String>(primary.surface),
        sentence: Value<String>(primary.sentence),
        bookId: Value<String>(primary.bookId),
        paragraphId: Value<String>(primary.paragraphId),
        contextSense: primary.contextSense.trim().isNotEmpty
            ? Value<String>(primary.contextSense)
            : const Value<String>.absent(),
        senseSource: primary.contextSense.trim().isNotEmpty
            ? Value<String>(primary.senseSource)
            : const Value<String>.absent(),
      ),
    );
  }

  Future<List<VocabWithSource>> hydrateVocabWithContextsAndProfiles(
    List<TypedResult> rows,
  ) async {
    if (rows.isEmpty) return const <VocabWithSource>[];
    final ids = rows.map((r) => r.readTable(vocabEntries).id).toList();
    final lemmas = rows
        .map((r) => r.readTable(vocabEntries).lemma.toLowerCase().trim())
        .toSet()
        .toList();
    final ctxRows = await (select(vocabContexts)
          ..where((t) => t.vocabId.isIn(ids))
          ..orderBy(<OrderingTerm Function(VocabContexts)>[
            (t) => OrderingTerm.desc(t.isPrimary),
            (t) => OrderingTerm.asc(t.createdAt),
          ]))
        .get();
    final profRows = await (select(vocabProfiles)
          ..where(
            (t) =>
                t.profileId.equals('local') &
                t.language.equals('en') &
                t.lemma.isIn(lemmas),
          ))
        .get();
    final profByLemma = <String, VocabProfile>{
      for (final p in profRows) p.lemma: p,
    };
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
        profile: profByLemma[entry.lemma.toLowerCase().trim()],
      );
    }).toList(growable: false);
  }
}
