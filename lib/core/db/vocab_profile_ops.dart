import 'package:drift/drift.dart';

import '../../features/vocab/domain/sm2.dart';
import '../../features/vocab/domain/vocab_profile_explainer.dart';
import 'app_database.dart';
import 'tables.dart';
import 'vocab_dao.dart';

/// Explainable local vocabulary archive operations on [VocabProfiles] (`L2`).
extension VocabProfileDaoOps on VocabDao {
  Future<VocabProfile?> getVocabProfile(
    String lemma, {
    String profileId = 'local',
    String language = 'en',
  }) {
    final norm = lemma.toLowerCase().trim();
    if (norm.isEmpty) return Future<VocabProfile?>.value(null);
    return (select(vocabProfiles)
          ..where(
            (t) =>
                t.profileId.equals(profileId) &
                t.language.equals(language) &
                t.lemma.equals(norm),
          )
          ..limit(1))
        .getSingleOrNull();
  }

  /// Watches standalone `known_words` profiles (words manually marked `我认识`
  /// that do not have a saved `vocab_entries` card) so they appear transparently
  /// in `生词 → 已掌握` and can be undone (`L2`).
  Stream<List<VocabProfile>> watchStandaloneKnownProfiles({
    String profileId = 'local',
    String language = 'en',
  }) {
    return customSelect(
      'SELECT 1',
      readsFrom: <TableInfo<Table, Object?>>{
        knownWords,
        vocabEntries,
        vocabProfiles,
      },
    ).watch().asyncMap(
      (_) =>
          getStandaloneKnownProfiles(profileId: profileId, language: language),
    );
  }

  Future<List<VocabProfile>> getStandaloneKnownProfiles({
    String profileId = 'local',
    String language = 'en',
  }) async {
    // Query only standalone rows. The subquery avoids both an unbounded
    // list of IN parameters and loading the text of every saved example.
    final saved = selectOnly(vocabEntries)
      ..addColumns([vocabEntries.lemma.trim().lower()]);
    final query =
        select(knownWords).join([
            leftOuterJoin(
              vocabProfiles,
              vocabProfiles.profileId.equals(profileId) &
                  vocabProfiles.language.equals(language) &
                  vocabProfiles.lemma.equalsExp(knownWords.lemma),
            ),
          ])
          ..where(knownWords.lemma.isNotInQuery(saved))
          ..orderBy([
            OrderingTerm.desc(knownWords.markedAt),
            OrderingTerm.asc(knownWords.lemma),
          ]);
    return (await query.get())
        .map((row) {
          final kw = row.readTable(knownWords);
          final existing = row.readTableOrNull(vocabProfiles);
          if (existing != null) return existing;
          return VocabProfile(
            profileId: profileId,
            language: language,
            lemma: kw.lemma,
            surface: kw.lemma,
            legacyVocabId: null,
            lastBookId: '',
            lastBookTitle: '',
            userState: VocabProfileUserState.known,
            lastAction: VocabProfileAction.known,
            stateSource: VocabStateSource.unknown,
            stateUpdatedAt: kw.markedAt,
            recentLookupDays: '',
            lastLookupDay: '',
            lastReviewOutcome: VocabReviewOutcome.none,
            lastReviewedAt: null,
            recentFirstAttemptLapses: 0,
            ruleVersion: kVocabProfileRuleVersion,
            revision: 1,
          );
        })
        .toList(growable: false);
  }

  /// Streams lemmas eligible for personal hint promotion (`近 14 天 >= 2 学习日`
  /// or `recentFirstAttemptLapses > 0`) when `adaptiveGlossEnabled` is active.
  Stream<Set<String>> watchAdaptiveBoostLemmas(DateTime Function() nowFn) {
    return select(vocabProfiles).watch().map((rows) {
      final now = nowFn();
      final out = <String>{};
      for (final row in rows) {
        if (shouldPromoteByPersonalProfile(row, now)) {
          out.add(row.lemma);
        }
      }
      return out;
    });
  }

  /// Records an active reader word lookup on its `04:00` local logical study day.
  /// Idempotent within the same logical day; never records prefetch or previews.
  Future<void> upsertActiveLookupProfile({
    required String lemma,
    String surface = '',
    String bookId = '',
    String bookTitle = '',
    String profileId = 'local',
    String language = 'en',
    DateTime? now,
  }) {
    final norm = lemma.toLowerCase().trim();
    if (norm.isEmpty) return Future<void>.value();
    final ts = now ?? DateTime.now();
    final dayToken = formatLogicalStudyDay(ts);

    return transaction(() async {
      final prev = await getVocabProfile(
        norm,
        profileId: profileId,
        language: language,
      );
      final mergedDays = mergeLookupStudyDay(prev?.recentLookupDays ?? '', ts);
      final resolvedTitle = bookTitle.trim().isNotEmpty
          ? bookTitle.trim()
          : ((await getBookTitleById(bookId)) ?? prev?.lastBookTitle ?? '');

      if (prev == null) {
        await into(vocabProfiles).insert(
          VocabProfilesCompanion.insert(
            profileId: Value<String>(profileId),
            language: Value<String>(language),
            lemma: norm,
            surface: Value<String>(
              surface.trim().isNotEmpty ? surface.trim() : norm,
            ),
            lastBookId: Value<String>(bookId.trim()),
            lastBookTitle: Value<String>(resolvedTitle),
            userState: const Value<String>(VocabProfileUserState.none),
            lastAction: const Value<String>(VocabProfileAction.lookup),
            stateSource: const Value<String>(VocabStateSource.manual),
            stateUpdatedAt: Value<DateTime?>(ts),
            recentLookupDays: Value<String>(mergedDays),
            lastLookupDay: Value<String>(dayToken),
            ruleVersion: const Value<int>(kVocabProfileRuleVersion),
            revision: const Value<int>(1),
          ),
        );
        if (profileId == 'local' && language == 'en') {
          await attachedDatabase.learningChanges?.wordChanged(
            norm,
            WordChange.observe,
          );
        }
        return;
      }

      final daysChanged = mergedDays != prev.recentLookupDays;
      await (update(vocabProfiles)..where(
            (t) =>
                t.profileId.equals(profileId) &
                t.language.equals(language) &
                t.lemma.equals(norm),
          ))
          .write(
            VocabProfilesCompanion(
              surface: surface.trim().isNotEmpty
                  ? Value<String>(surface.trim())
                  : const Value<String>.absent(),
              lastBookId: bookId.trim().isNotEmpty
                  ? Value<String>(bookId.trim())
                  : const Value<String>.absent(),
              lastBookTitle: resolvedTitle.isNotEmpty
                  ? Value<String>(resolvedTitle)
                  : const Value<String>.absent(),
              recentLookupDays: Value<String>(mergedDays),
              lastLookupDay: Value<String>(dayToken),
              revision: Value<int>(
                daysChanged ? prev.revision + 1 : prev.revision,
              ),
            ),
          );
      if (daysChanged && profileId == 'local' && language == 'en') {
        await attachedDatabase.learningChanges?.wordChanged(
          norm,
          WordChange.observe,
        );
      }
    });
  }

  /// Internal helper updating or inserting [VocabProfiles] inside transactions.
  Future<void> syncProfileLifecycle({
    required String lemma,
    required String userState,
    required String lastAction,
    required String stateSource,
    required DateTime updatedAt,
    String? surface,
    String? legacyVocabId,
    String? bookId,
    String? bookTitle,
    String? reviewOutcome,
    DateTime? reviewedAt,
    int? lapseDelta,
    bool resetLapses = false,
    String profileId = 'local',
    String language = 'en',
  }) async {
    final norm = lemma.toLowerCase().trim();
    if (norm.isEmpty) return;
    final prev = await getVocabProfile(
      norm,
      profileId: profileId,
      language: language,
    );
    final nextLapses = resetLapses
        ? 0
        : ((prev?.recentFirstAttemptLapses ?? 0) + (lapseDelta ?? 0)).clamp(
            0,
            999,
          );
    final cleanSurface = (surface != null && surface.trim().isNotEmpty)
        ? surface.trim()
        : (prev?.surface.isNotEmpty == true ? prev!.surface : norm);
    final nextBookId = (bookId != null && bookId.trim().isNotEmpty)
        ? bookId.trim()
        : (prev?.lastBookId ?? '');
    final nextBookTitle = (bookTitle != null && bookTitle.trim().isNotEmpty)
        ? bookTitle.trim()
        : (prev?.lastBookTitle ?? '');

    await into(vocabProfiles).insertOnConflictUpdate(
      VocabProfilesCompanion.insert(
        profileId: Value<String>(profileId),
        language: Value<String>(language),
        lemma: norm,
        surface: Value<String>(cleanSurface),
        legacyVocabId: Value<String?>(legacyVocabId ?? prev?.legacyVocabId),
        lastBookId: Value<String>(nextBookId),
        lastBookTitle: Value<String>(nextBookTitle),
        userState: Value<String>(userState),
        lastAction: Value<String>(lastAction),
        stateSource: Value<String>(stateSource),
        stateUpdatedAt: Value<DateTime?>(updatedAt),
        recentLookupDays: Value<String>(prev?.recentLookupDays ?? ''),
        lastLookupDay: Value<String>(prev?.lastLookupDay ?? ''),
        lastReviewOutcome: Value<String>(
          reviewOutcome ?? prev?.lastReviewOutcome ?? VocabReviewOutcome.none,
        ),
        lastReviewedAt: Value<DateTime?>(reviewedAt ?? prev?.lastReviewedAt),
        recentFirstAttemptLapses: Value<int>(nextLapses),
        ruleVersion: const Value<int>(kVocabProfileRuleVersion),
        revision: Value<int>((prev?.revision ?? 0) + 1),
      ),
    );
  }

  /// Clears only personalized query-frequency & first-attempt lapse statistics
  /// while preserving all saved vocab entries, contexts, SM-2 review states, and
  /// manual `known_words` (`L2`: `重置个性化统计前说明影响，保留收藏和复习进度`).
  Future<int> resetPersonalizationProfileStats() {
    return transaction(() async {
      final rows = await select(vocabProfiles).get();
      var touched = 0;
      for (final r in rows) {
        if (r.recentLookupDays.isEmpty &&
            r.lastLookupDay.isEmpty &&
            r.recentFirstAttemptLapses == 0) {
          continue;
        }
        await (update(vocabProfiles)..where(
              (t) =>
                  t.profileId.equals(r.profileId) &
                  t.language.equals(r.language) &
                  t.lemma.equals(r.lemma),
            ))
            .write(
              VocabProfilesCompanion(
                recentLookupDays: const Value<String>(''),
                lastLookupDay: const Value<String>(''),
                recentFirstAttemptLapses: const Value<int>(0),
                revision: Value<int>(r.revision + 1),
              ),
            );
        if (r.profileId == 'local' && r.language == 'en') {
          await attachedDatabase.learningChanges?.wordChanged(
            r.lemma,
            WordChange.reset,
          );
        }
        touched++;
      }
      return touched;
    });
  }

  Future<void> performMarkWordKnown(
    String lemma,
    DateTime markedAt, {
    String source = VocabStateSource.manual,
    String surface = '',
    String bookId = '',
    String bookTitle = '',
  }) {
    final normalized = lemma.toLowerCase().trim();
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
