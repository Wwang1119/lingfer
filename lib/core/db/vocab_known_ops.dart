import 'package:drift/drift.dart';

import '../../features/vocab/domain/sm2.dart';
import 'app_database.dart';
import 'tables.dart';
import 'vocab_dao.dart';

/// Keep the explicit known marker, saved card and schedule consistent.
extension VocabKnownOps on VocabDao {
  Future<void> performMarkWordKnown(
    String lemma,
    DateTime markedAt, {
    String source = VocabStateSource.manual,
    String surface = '',
    String bookId = '',
    String bookTitle = '',
  }) {
    final normalized = lemma.toLowerCase().trim();
    if (normalized.isEmpty) return Future<void>.value();
    return transaction(() async {
      await into(knownWords).insertOnConflictUpdate(
        KnownWordsCompanion.insert(lemma: normalized, markedAt: markedAt),
      );
      final existingEntry = await getVocabByLemma(normalized);
      if (existingEntry != null) {
        await (update(
          vocabEntries,
        )..where((t) => t.lemma.equals(normalized))).write(
          VocabEntriesCompanion(
            status: const Value<String>(VocabStatus.mastered),
            masteredAt: Value<DateTime?>(markedAt),
          ),
        );
      }
      final resolvedTitle = bookTitle.trim().isNotEmpty
          ? bookTitle.trim()
          : ((await getBookTitleById(bookId)) ?? '');
      await syncProfileLifecycle(
        lemma: normalized,
        surface: surface.isNotEmpty ? surface : existingEntry?.surface,
        legacyVocabId: existingEntry?.id,
        bookId: bookId.isNotEmpty ? bookId : existingEntry?.bookId,
        bookTitle: resolvedTitle,
        userState: existingEntry != null
            ? VocabProfileUserState.mastered
            : VocabProfileUserState.known,
        lastAction: source == VocabStateSource.algorithm
            ? VocabProfileAction.autoMaster
            : VocabProfileAction.known,
        stateSource: source,
        updatedAt: markedAt,
      );
      await attachedDatabase.learningChanges?.wordChanged(
        normalized,
        source == VocabStateSource.algorithm
            ? WordChange.review
            : WordChange.manual,
      );
    });
  }

  Future<void> performUnmarkWordKnown(String lemma, {DateTime? now}) {
    final normalized = lemma.toLowerCase().trim();
    if (normalized.isEmpty) return Future<void>.value();
    final ts = now ?? DateTime.now();
    return transaction(() async {
      await (delete(knownWords)..where((t) => t.lemma.equals(normalized))).go();
      final existingEntry = await getVocabByLemma(normalized);
      await syncProfileLifecycle(
        lemma: normalized,
        legacyVocabId: existingEntry?.id,
        userState: existingEntry != null
            ? (existingEntry.status == VocabStatus.mastered
                  ? VocabProfileUserState.mastered
                  : VocabProfileUserState.saved)
            : VocabProfileUserState.none,
        lastAction: VocabProfileAction.undoKnown,
        stateSource: VocabStateSource.manual,
        updatedAt: ts,
      );
      await attachedDatabase.learningChanges?.wordChanged(
        normalized,
        WordChange.manual,
      );
    });
  }

  Future<void> performRelearnVocab({
    required String vocabId,
    required String lemma,
    required DateTime dueAt,
    DateTime? updatedAt,
  }) {
    final normalized = lemma.toLowerCase().trim();
    if (normalized.isEmpty) return Future<void>.value();
    return transaction(() async {
      final entry = await getVocabByLemma(normalized);
      if (entry == null ||
          entry.id != vocabId ||
          entry.status != VocabStatus.mastered) {
        throw StateError('Saved word changed before re-learning');
      }
      await (delete(knownWords)..where((t) => t.lemma.equals(normalized))).go();
      await (update(vocabEntries)..where((t) => t.id.equals(vocabId))).write(
        const VocabEntriesCompanion(
          status: Value<String>(VocabStatus.learning),
          masteredAt: Value<DateTime?>(null),
        ),
      );
      final updated =
          await (update(
            reviewStates,
          )..where((t) => t.vocabId.equals(vocabId))).write(
            ReviewStatesCompanion(
              repetitions: const Value<int>(0),
              intervalDays: const Value<int>(0),
              dueAt: Value<DateTime>(dueAt),
            ),
          );
      // Older imports and mastered-only sync records can lack a schedule.
      if (updated == 0) {
        await into(reviewStates).insert(
          ReviewStatesCompanion.insert(
            vocabId: vocabId,
            ease: Sm2State.initialEase,
            intervalDays: 0,
            repetitions: 0,
            dueAt: dueAt,
          ),
        );
      }
      await syncProfileLifecycle(
        lemma: normalized,
        legacyVocabId: vocabId,
        userState: VocabProfileUserState.relearning,
        lastAction: VocabProfileAction.relearn,
        stateSource: VocabStateSource.manual,
        updatedAt: updatedAt ?? DateTime.now(),
      );
      await attachedDatabase.learningChanges?.wordChanged(
        normalized,
        WordChange.manual,
      );
    });
  }
}
