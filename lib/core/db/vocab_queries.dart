import 'package:drift/drift.dart';

import '../../app/strings.dart';
import 'app_database.dart';
import 'tables.dart';
import 'vocab_dao.dart';

/// Bounded review batches and hydration for both the list and single cards.
extension VocabQueries on VocabDao {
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
                (t) => OrderingTerm.asc(t.id),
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
