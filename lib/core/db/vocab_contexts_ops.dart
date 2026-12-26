import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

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
/// - Relink missing or re-imported source books reliably.
extension VocabContextsOps on VocabDao {
  Future<List<VocabContext>> getContextsForVocab(String vocabId) {
    return (select(vocabContexts)
          ..where((t) => t.vocabId.equals(vocabId))
          ..orderBy(<OrderingTerm Function(VocabContexts)>[
            (t) => OrderingTerm.desc(t.isPrimary),
            (t) => OrderingTerm.asc(t.createdAt),
            (t) => OrderingTerm.asc(t.id),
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
    VocabContext? expected,
  }) {
    return transaction(() async {
      final target =
          await (select(vocabContexts)..where(
                (t) => t.id.equals(contextId) & t.vocabId.equals(vocabId),
              ))
              .getSingleOrNull();
      if (target == null || (expected != null && target != expected)) {
        throw const VocabEditConflict();
      }
      if (target.isPrimary) return;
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
    VocabEntry? expectedEntry,
    VocabContext? expectedContext,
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
      if (previous == null ||
          (expectedEntry != null && expectedEntry != previous.entry)) {
        throw const VocabEditConflict();
      }
      final id = (contextId == null || contextId.isEmpty)
          ? previous.primaryContext?.id
          : contextId;
      if (expectedContext != null &&
          (id != expectedContext.id ||
              !previous.contexts.contains(expectedContext))) {
        throw const VocabEditConflict();
      }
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
        if (previous.profile case final profile?) {
          await moveSavedProfile(profile, cleanLemma, surface);
        }
      }
      if (id != null) {
        if (!previous.contexts.any((ctx) => ctx.id == id)) {
          throw const VocabEditConflict();
        }
        await (update(
          vocabContexts,
        )..where((t) => t.id.equals(id) & t.vocabId.equals(vocabId))).write(
          VocabContextsCompanion(
            surface: Value<String>(surface.trim()),
            sentence: Value<String>(sentence.trim()),
            contextSense: Value<String>(contextSense.trim()),
            senseSource: Value<String>(senseSource),
          ),
        );
      } else if (sentence.trim().isNotEmpty) {
        // A meaning-only card can regain its first example. Keep the card ID
        // and existing schedule, and include the new row in example sync.
        final entry = previous.entry;
        final title = await getBookTitleById(entry.bookId);
        await into(vocabContexts).insert(
          VocabContextsCompanion.insert(
            id: const Uuid().v4(),
            vocabId: vocabId,
            surface: surface.trim(),
            sentence: sentence.trim(),
            contextSense: contextSense.trim(),
            senseSource: Value(senseSource),
            bookId: entry.bookId,
            paragraphId: entry.paragraphId,
            bookTitleSnapshot: Value(title ?? ''),
            isPrimary: const Value(true),
            createdAt: DateTime.now(),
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

  /// Deletes a single example context (`删除单条例句`).
  /// If it was the last example sentence, clears `entry.sentence` & location
  /// while keeping `entry.dictSense` / `entry.contextSense` & `reviewStates` so
  /// the word remains reviewable by meaning (`删除最后一条例句后仍可用词义复习`).
  Future<void> deleteVocabContext({
    required String vocabId,
    required String contextId,
    VocabContext? expected,
  }) {
    return transaction(() async {
      if (expected != null) {
        final current =
            await (select(vocabContexts)..where(
                  (t) => t.id.equals(contextId) & t.vocabId.equals(vocabId),
                ))
                .getSingleOrNull();
        if (current != expected) throw const VocabEditConflict();
      }
      final deleted = await (delete(
        vocabContexts,
      )..where((t) => t.id.equals(contextId) & t.vocabId.equals(vocabId))).go();
      if (deleted != 1) throw const VocabEditConflict();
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
}
