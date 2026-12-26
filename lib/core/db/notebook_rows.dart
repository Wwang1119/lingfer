import 'package:drift/drift.dart';

import 'app_database.dart';
import 'vocab_dao.dart';

/// Compact display fields for an example. Full passages are read only for a
/// requested word. Multiple usages share the same card ID and schedule.
typedef NotebookRow = ({
  String id,
  String lemma,
  String status,
  DateTime created,
  String? stateSource,
  DateTime? due,
  String? usageId,
  String bookId,
  String title,
  String sense,
});

typedef NotebookSnapshot = ({List<NotebookRow> rows, List<VocabProfile> known});
typedef UsageKey = (String, String?);
typedef NotebookHits = ({
  Map<UsageKey, String?> direct,
  Set<String> dictionary,
});

extension NotebookQueries on VocabDao {
  Stream<QueryRow> _notebookUpdates({bool includeKnown = false}) =>
      customSelect(
        'SELECT 1',
        readsFrom: {
          vocabEntries,
          vocabContexts,
          vocabProfiles,
          books,
          reviewStates,
          if (includeKnown) knownWords,
        },
      ).watchSingle();

  Stream<VocabWithSource?> watchCard(String id) => _notebookUpdates().asyncMap(
    (_) => transaction(() => getVocabWithSourceById(id)),
  );

  Stream<NotebookSnapshot> watchNotebook() =>
      _notebookUpdates(includeKnown: true).asyncMap((_) => readNotebook());

  /// Keep standalone known words and saved cards in the same SQLite snapshot.
  /// A save or removal therefore cannot briefly show both copies, or neither.
  Future<NotebookSnapshot> readNotebook() => transaction(() async {
    final rows =
        await customSelect("""
      SELECT v.id, v.lemma, v.status, v.created_at, p.state_source,
        r.due_at, c.id AS usage_id,
        trim(coalesce(c.book_id, v.book_id)) AS source,
        coalesce(nullif(trim(b.title), ''), trim(c.book_title_snapshot), '') AS title,
        substr(coalesce(nullif(trim(coalesce(c.context_sense, v.context_sense)), ''),
          trim(v.dict_sense)), 1, 160) AS brief
      FROM vocab_entries v
      LEFT JOIN vocab_contexts c ON c.vocab_id = v.id
      LEFT JOIN books b ON b.id = coalesce(c.book_id, v.book_id)
      LEFT JOIN review_states r ON r.vocab_id = v.id
      LEFT JOIN vocab_profiles p ON p.profile_id = 'local' AND p.language = 'en'
        AND p.lemma = lower(trim(v.lemma))
      ORDER BY v.created_at DESC, v.id, c.is_primary DESC, c.created_at, c.id
    """)
            .map(
              (row) => (
                id: row.read<String>('id'),
                lemma: row.read<String>('lemma'),
                status: row.read<String>('status'),
                created: row.read<DateTime>('created_at'),
                stateSource: row.readNullable<String>('state_source'),
                due: row.readNullable<DateTime>('due_at'),
                usageId: row.readNullable<String>('usage_id'),
                bookId: row.read<String>('source'),
                title: row.read<String>('title'),
                sense: row.read<String>('brief').split('\n').first,
              ),
            )
            .get();
    return (rows: rows, known: await getStandaloneKnownProfiles());
  });

  // A clipped English word before the match is distracting. Limit trimming
  // to the prefix so even an unusually long search term remains visible.
  String? _wholeWords(String? excerpt) {
    if (excerpt == null) return null;
    if (excerpt.startsWith('…')) {
      final firstSpace = excerpt.indexOf(RegExp(r'\s'));
      if (firstSpace > 0 && firstSpace < 18) {
        return '…${excerpt.substring(firstSpace).trimLeft()}';
      }
    }
    return excerpt;
  }

  /// Literal matching returns IDs and a bounded excerpt only for hits in the
  /// passage. The normal list and ordinary word lookups omit the passage.
  Stream<NotebookHits> watchNotebookMatches(String query) {
    if (query.isEmpty) {
      return Stream.value((
        direct: <UsageKey, String?>{},
        dictionary: <String>{},
      ));
    }
    // Fold curly apostrophes and common hyphen variants in both the snippets
    // and the query. No SQL LIKE wildcards, so %, _ and quotes stay literal.
    String position(String column) =>
        """
      instr(lower(replace(replace(replace($column,'’',char(39)),'‑','-'),'‐','-')), ?1)
    """;
    final predicate = [
      'v.lemma',
      'coalesce(c.surface,v.surface)',
      'coalesce(c.context_sense,v.context_sense)',
      "coalesce(nullif(trim(b.title),''),c.book_title_snapshot,'')",
    ].map(position).join(' OR ');
    return customSelect(
      """
      WITH matches AS (
        SELECT v.id, c.id AS usage_id, coalesce(c.sentence,v.sentence) AS original,
          CASE WHEN ($predicate) THEN -1
            ELSE ${position('coalesce(c.sentence,v.sentence)')} END AS hit,
          ${position('v.dict_sense')} AS in_dictionary
        FROM vocab_entries v
        LEFT JOIN vocab_contexts c ON c.vocab_id = v.id
        LEFT JOIN books b ON b.id = coalesce(c.book_id, v.book_id)
      )
      SELECT id, usage_id, hit,
        CASE WHEN hit>0 AND length(original)<=64 THEN original
             WHEN hit>0 THEN
          (CASE WHEN hit>18 THEN '…' ELSE '' END) ||
          substr(original,max(1,hit-17),64) ||
          (CASE WHEN length(original)>=max(1,hit-17)+64 THEN '…' ELSE '' END)
        END AS excerpt
      FROM matches WHERE hit<>0 OR in_dictionary>0
    """,
      variables: [Variable.withString(query)],
      readsFrom: {vocabEntries, vocabContexts, books},
    ).watch().map((rows) {
      final direct = <UsageKey, String?>{};
      final dictionary = <String>{};
      for (final row in rows) {
        final id = row.read<String>('id');
        if (row.read<int>('hit') != 0) {
          direct[(id, row.readNullable<String>('usage_id'))] = _wholeWords(
            row.readNullable<String>('excerpt'),
          );
        } else {
          dictionary.add(id);
        }
      }
      return (direct: direct, dictionary: dictionary);
    });
  }
}
