import 'package:drift/drift.dart';

import '../../features/lexicon/domain/adaptive_gloss_planner.dart';
import '../../features/vocab/domain/vocab_profile_explainer.dart';
import 'app_database.dart';
import 'tables.dart';
import 'vocab_dao.dart';

final RegExp _windowCandidateTokenRegex =
    RegExp(r"[A-Za-z]{3,}(?:['’-][A-Za-z]+)*");

/// Extracts normalized candidate word stems from a reading window (paragraphs
/// or PDF page layouts) so profile signals can be fetched in a single batched
/// SQLite `IN (...)` query rather than per-word DB reads (`L3`).
Set<String> extractWindowCandidateLemmasFromTexts(Iterable<String> texts) {
  final out = <String>{};
  for (final text in texts) {
    if (text.isEmpty) continue;
    for (final match in _windowCandidateTokenRegex.allMatches(text)) {
      final raw = text
          .substring(match.start, match.end)
          .replaceAll('’', "'")
          .toLowerCase();
      final clean = raw.endsWith("'s")
          ? raw.substring(0, raw.length - 2)
          : (raw.endsWith("'") ? raw.substring(0, raw.length - 1) : raw);
      if (clean.length < 3) continue;
      out.add(clean);
      // Include lightweight morphological base stems so inflected tokens in the
      // window match stored canonical lemmas without per-word DB queries.
      if (clean.endsWith('ies') && clean.length > 4) {
        out.add('${clean.substring(0, clean.length - 3)}y');
      } else if (clean.endsWith('ied') && clean.length > 4) {
        out.add('${clean.substring(0, clean.length - 3)}y');
      } else if (clean.endsWith('es') && clean.length > 4) {
        out.add(clean.substring(0, clean.length - 2));
        out.add(clean.substring(0, clean.length - 1));
      } else if (clean.endsWith('s') && !clean.endsWith('ss')) {
        out.add(clean.substring(0, clean.length - 1));
      } else if (clean.endsWith('ed') && clean.length > 4) {
        final stem = clean.substring(0, clean.length - 2);
        out.add(stem);
        out.add('${stem}e');
      } else if (clean.endsWith('ing') && clean.length > 5) {
        final stem = clean.substring(0, clean.length - 3);
        out.add(stem);
        out.add('${stem}e');
      }
    }
  }
  return out;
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
    final profilesByLemma = <String, VocabProfile>{};
    final repsByLemma = <String, int>{};

    const chunkSize = 400;
    for (var offset = 0; offset < unique.length; offset += chunkSize) {
      final end = (offset + chunkSize < unique.length)
          ? offset + chunkSize
          : unique.length;
      final chunk = unique.sublist(offset, end);

      final profRows = await (select(vocabProfiles)
            ..where(
              (t) =>
                  t.profileId.equals(profileId) &
                  t.language.equals(language) &
                  t.lemma.isIn(chunk),
            ))
          .get();
      for (final p in profRows) {
        profilesByLemma[p.lemma] = p;
      }

      final reviewJoinRows = await (select(vocabEntries).join(<Join<HasResultSet, dynamic>>[
        innerJoin(reviewStates, reviewStates.vocabId.equalsExp(vocabEntries.id)),
      ])
            ..where(vocabEntries.lemma.isIn(chunk)))
          .get();
      for (final row in reviewJoinRows) {
        final ve = row.readTable(vocabEntries);
        final rs = row.readTable(reviewStates);
        repsByLemma[ve.lemma.toLowerCase().trim()] = rs.repetitions;
      }
    }

    if (profilesByLemma.isEmpty && repsByLemma.isEmpty) {
      return const <String, AdaptiveWordSignal>{};
    }

    final signals = <String, AdaptiveWordSignal>{};
    final allMatchedLemmas = <String>{
      ...profilesByLemma.keys,
      ...repsByLemma.keys,
    };
    for (final lemma in allMatchedLemmas) {
      final p = profilesByLemma[lemma];
      final reps = repsByLemma[lemma] ?? 0;
      final lookupDays = p == null
          ? 0
          : countLookupDaysWithinWindow(p.recentLookupDays, cutoffTime);
      signals[lemma] = AdaptiveWordSignal(
        lemma: lemma,
        lookupDays14d: lookupDays,
        recentFirstAttemptLapses: p?.recentFirstAttemptLapses ?? 0,
        lastReviewOutcome: p?.lastReviewOutcome ?? VocabReviewOutcome.none,
        repetitions: reps,
        stateSource: p?.stateSource ?? VocabStateSource.unknown,
        ruleVersion: p?.ruleVersion ?? kVocabProfileRuleVersion,
        revision: p?.revision ?? 1,
      );
    }
    return signals;
  }
}
