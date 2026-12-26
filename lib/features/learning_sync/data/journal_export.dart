part of 'learning_journal.dart';

extension JournalExport on LearningJournal {
  /// Portable inspection and recovery copy. Omit paths, book files, account
  /// identifiers and credentials. A local export includes *held* drafts too.
  Future<String> exportRecords() => db.transaction(() async {
    final words = await _read("""
      SELECT v.id, v.lemma, v.surface, v.dict_sense, v.context_sense, v.sense_source, v.status,
        r.ease, r.interval_days, r.repetitions, r.due_at, r.last_reviewed_at,
        p.recent_lookup_days, p.recent_first_attempt_lapses, p.state_source, p.last_review_outcome
      FROM vocab_entries v LEFT JOIN review_states r ON v.id=r.vocab_id
      LEFT JOIN vocab_profiles p ON v.lemma=p.lemma AND p.profile_id='local' AND p.language='en'
      ORDER BY v.lemma
    """);
    final examples = await _read(
      """SELECT vocab_id, surface, sentence, context_sense, sense_source, is_primary
      FROM vocab_contexts ORDER BY vocab_id,created_at""",
    );
    final known = await _read(
      'SELECT lemma,marked_at FROM known_words ORDER BY lemma',
    );
    final positions = <SyncMap>[];
    for (final book in await db.booksDao.getAllBooks()) {
      final key = editionKey(book);
      if (key == null || book.lastOpenedAt == null) continue;
      final payload = await _positionPayload(book);
      if (payload != null) positions.add({'edition': key, ...payload});
    }
    return jsonEncode({
      'format': 'lingfer-learning-export-v1',
      'saved_at': DateTime.now().toUtc().toIso8601String(),
      'vocabulary': [for (final row in words) row.data],
      'examples': [for (final row in examples) row.data],
      'known': [for (final row in known) row.data],
      'positions': positions,
      'unsent': jsonDecode(await exportPending()),
    });
  });
}
