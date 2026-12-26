import 'package:drift/drift.dart';

import '../../features/lexicon/domain/adaptive_gloss_planner.dart';
import '../../features/lexicon/domain/lexicon_models.dart';
import '../../features/lexicon/domain/word_forms.dart';
import '../../features/vocab/domain/vocab_profile_explainer.dart';
import 'tables.dart';
import 'vocab_dao.dart';

/// Include both rule-based stems and dictionary exchanges (e.g. went → go).
/// No per-token lookup or sentence materialization is needed.
Set<String> extractWindowCandidateLemmasFromTexts(
  Iterable<String> texts, {
  LexiconDataSource? lexicon,
}) {
  final words = <String>{};
  for (final text in texts) {
    for (final match in wordTokenPattern.allMatches(text)) {
      final form = stripPossessive(match.group(0)!).toLowerCase();
      if (form.length >= 2) words.add(form);
    }
  }
  final candidates = <String>{
    ...words,
    for (final form in words) ...suffixCandidates(form),
  };
  if (lexicon != null) candidates.addAll(lexicon.baseLemmasFor(candidates));
  return candidates;
}

/// Window-batched [AdaptiveWordSignal] queries on [VocabDao] (`L3`).
extension VocabWindowBatchDaoOps on VocabDao {
  /// Emits a monotonic tick whenever `vocab_profiles`, `vocab_entries`,
  /// `review_states`, or `known_words` mutates so the reader can refresh its
  /// window batch cleanly.
  Stream<int> watchAdaptiveProfileMutationTick() {
    var tick = 0;
    return customSelect(
      'SELECT 1',
      readsFrom: <TableInfo<Table, Object?>>{
        vocabProfiles,
        vocabEntries,
        reviewStates,
        knownWords,
      },
    ).watch().map((_) => ++tick);
  }

  /// Batch-loads [AdaptiveWordSignal] records for [candidateLemmas] in chunks of
  /// at most 400 bind variables (never querying SQLite per word).
  Future<Map<String, AdaptiveWordSignal>> getAdaptiveSignalsForLemmasBatch(
    Iterable<String> candidateLemmas, {
    String profileId = 'local',
    String language = 'en',
    DateTime? asOf,
  }) async {
    final unique = candidateLemmas
        .map((s) => s.toLowerCase().trim())
        .where((s) => s.length >= 2)
        .toSet()
        .toList(growable: false);
    if (unique.isEmpty) {
      return const <String, AdaptiveWordSignal>{};
    }

    final cutoffTime = asOf ?? DateTime.now();
    final signals = <String, AdaptiveWordSignal>{};
    // The legacy saved-word and review tables belong to local English only.
    final withReviews = profileId == 'local' && language == 'en';
    const chunkSize = 400;
    for (var offset = 0; offset < unique.length; offset += chunkSize) {
      final chunk = unique.sublist(
        offset,
        (offset + chunkSize).clamp(0, unique.length),
      );
      final values = List.filled(chunk.length, '(?)').join(',');
      final rows = await customSelect(
        """
        WITH candidates(lemma) AS (VALUES $values)
        SELECT c.lemma, p.recent_lookup_days, p.recent_first_attempt_lapses,
          p.last_review_outcome, p.state_source, p.rule_version, p.revision,
          max(r.repetitions) AS reps
        FROM candidates c
        LEFT JOIN vocab_profiles p ON p.profile_id = ? AND p.language = ?
          AND p.lemma = c.lemma
        LEFT JOIN vocab_entries v ON v.lemma = c.lemma AND ? = 1
        LEFT JOIN review_states r ON r.vocab_id = v.id
        WHERE p.lemma IS NOT NULL OR r.vocab_id IS NOT NULL
        GROUP BY c.lemma
        """,
        variables: [
          for (final word in chunk) Variable.withString(word),
          Variable.withString(profileId),
          Variable.withString(language),
          Variable.withInt(withReviews ? 1 : 0),
        ],
        readsFrom: {vocabProfiles, vocabEntries, reviewStates},
      ).get();
      for (final row in rows) {
        final lemma = row.read<String>('lemma');
        final days = row.readNullable<String>('recent_lookup_days') ?? '';
        signals[lemma] = AdaptiveWordSignal(
          lemma: lemma,
          lookupDays14d: days.isEmpty
              ? 0
              : countLookupDaysWithinWindow(days, cutoffTime),
          recentFirstAttemptLapses:
              row.readNullable<int>('recent_first_attempt_lapses') ?? 0,
          lastReviewOutcome:
              row.readNullable<String>('last_review_outcome') ??
              VocabReviewOutcome.none,
          repetitions: row.readNullable<int>('reps') ?? 0,
          stateSource:
              row.readNullable<String>('state_source') ??
              VocabStateSource.unknown,
          ruleVersion:
              row.readNullable<int>('rule_version') ?? kVocabProfileRuleVersion,
          revision: row.readNullable<int>('revision') ?? 1,
        );
      }
    }
    return signals;
  }
}
