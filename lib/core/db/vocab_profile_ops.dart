import 'package:drift/drift.dart';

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
    String? lemma,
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
    if (lemma != null) query.where(knownWords.lemma.equals(lemma));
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
    return (select(vocabProfiles)..where(
          (t) =>
              t.profileId.equals('local') &
              t.language.equals('en') &
              (t.recentLookupDays.isNotValue('') |
                  t.recentFirstAttemptLapses.isBiggerThanValue(0)),
        ))
        .watch()
        .map((rows) {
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

  /// One transaction with the spelling correction. An unsaved lookup for
  /// the corrected spelling can already have its own learning history.
  Future<void> moveSavedProfile(
    VocabProfile original,
    String lemma,
    String surface,
  ) async {
    final prior = await getVocabProfile(lemma);
    final days = parseLookupStudyDays(
      '${original.recentLookupDays},${prior?.recentLookupDays ?? ''}',
    );
    final revision = prior != null && prior.revision > original.revision
        ? prior.revision
        : original.revision;
    await (delete(vocabProfiles)..where(
          (p) =>
              p.profileId.equals(original.profileId) &
              p.language.equals(original.language) &
              p.lemma.equals(original.lemma),
        ))
        .go();
    await into(vocabProfiles).insertOnConflictUpdate(
      original
          .copyWith(
            lemma: lemma,
            surface: surface.trim(),
            revision: revision + 1,
            recentLookupDays:
                (days.length > 14 ? days.sublist(days.length - 14) : days).join(
                  ',',
                ),
            lastLookupDay: days.lastOrNull ?? original.lastLookupDay,
          )
          .toCompanion(false),
    );
  }

  /// Clears only personalized query-frequency & first-attempt lapse statistics
  /// while preserving all saved vocab entries, contexts, SM-2 review states, and
  /// manual `known_words` (`L2`: `重置个性化统计前说明影响，保留收藏和复习进度`).
  Future<int> resetPersonalizationProfileStats() {
    return transaction(() async {
      const changed =
          "profile_id = 'local' AND language = 'en' AND "
          "(recent_lookup_days <> '' OR last_lookup_day <> '' OR recent_first_attempt_lapses <> 0)";
      final sink = attachedDatabase.learningChanges;
      // The journal stores only saved or known words. Lookups of unrelated
      // text must never create sync objects during a local history reset.
      final pending = sink == null
          ? const <String>[]
          : await customSelect(
              'SELECT lemma FROM vocab_profiles WHERE $changed '
              'AND lemma IN (SELECT lemma FROM vocab_entries UNION SELECT lemma FROM known_words) ORDER BY lemma',
              readsFrom: {vocabProfiles, vocabEntries, knownWords},
            ).map((row) => row.read<String>('lemma')).get();
      final touched = await customUpdate(
        "UPDATE vocab_profiles SET recent_lookup_days = '', last_lookup_day = '', "
        'recent_first_attempt_lapses = 0, revision = revision + 1 WHERE $changed',
        updates: {vocabProfiles},
      );
      for (final lemma in pending) {
        await sink!.wordChanged(lemma, WordChange.reset);
      }
      return touched;
    });
  }
}
