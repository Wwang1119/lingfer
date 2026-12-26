part of 'learning_journal.dart';

String? editionKey(Book? book) {
  final hash = book?.contentHash?.toLowerCase();
  if (hash == null || !SyncKeys.hash.hasMatch(hash)) return null;
  final catalog = catalogEpubIds[hash];
  return catalog == null ? 'file:$hash' : 'catalog:$catalog:$hash';
}

extension _Capture on LearningJournal {
  Future<void> _skip(String kind, String id) => _write(
    'INSERT OR IGNORE INTO learning_skipped(kind,local_id) VALUES(?,?)',
    [kind, id],
  );
  Future<void> _clearSkip(String kind, String id) => _write(
    'DELETE FROM learning_skipped WHERE kind=? AND local_id=?',
    [kind, id],
  );

  Future<void> _captureWord(
    String raw,
    WordChange change, {
    bool resolve = false,
  }) async {
    final normalized = raw.trim().toLowerCase();
    final state = await _state();
    if (state.readNullable<String>('generation') == null) return;
    final entry = await db.vocabDao.getVocabByLemma(normalized);
    final known = await (db.select(
      db.knownWords,
    )..where((r) => r.lemma.equals(normalized))).getSingleOrNull();
    final key = SyncKeys.word(normalized);
    if (entry == null && known == null) {
      // A plain lookup is never a word upload or a deletion.
      if (change == WordChange.observe || change == WordChange.reset) return;
      await _clearSkip('word', normalized);
      if (key != null) await _enqueue('word', key, 'delete', null);
      return;
    }
    if (key == null) return _skip('word', normalized);
    final profile = await db.vocabDao.getVocabProfile(normalized);
    final review = entry == null
        ? null
        : await (db.select(
            db.reviewStates,
          )..where((r) => r.vocabId.equals(entry.id))).getSingleOrNull();
    final surface = (entry?.surface ?? profile?.surface ?? normalized).trim();
    final days = parseLookupStudyDays(profile?.recentLookupDays ?? '');
    final last = review?.lastReviewedAt;
    final prior = await _latestPayload(key);
    final lastReview = prior?['review'] as SyncMap?;
    final preserveDay = last != null && lastReview?['last'] == _sec(last);
    final payload = <String, dynamic>{
      'surface': SyncKeys.surface.hasMatch(surface) && surface.length <= 96
          ? surface
          : key.substring(3),
      'state': entry == null ? 'known' : entry.status,
      'origin': profile?.stateSource ?? 'unknown',
      'days': days.length > 14 ? days.sublist(days.length - 14) : days,
      'lapses': profile?.recentFirstAttemptLapses ?? 0,
      'review': review == null
          ? null
          : <String, dynamic>{
              'rule': 1,
              'due': _sec(review.dueAt),
              'last': last == null ? null : _sec(last),
              'ease': review.ease,
              'interval': review.intervalDays,
              'repetitions': review.repetitions,
              'outcome': profile?.lastReviewOutcome ?? 'none',
              'day': last == null
                  ? null
                  : preserveDay
                  ? lastReview!['day']
                  : formatLogicalStudyDay(last),
              'offset': preserveDay
                  ? lastReview!['offset']
                  : (last ?? review.dueAt).toLocal().timeZoneOffset.inMinutes,
            },
    };
    if (!validPayload('word', key, payload)) return _skip('word', normalized);
    await _clearSkip('word', normalized);
    final action = switch (change) {
      WordChange.manual when payload['origin'] == 'manual' => 'manual',
      WordChange.review when last != null => 'review',
      WordChange.observe when prior != null => 'observe',
      WordChange.reset when prior != null => 'reset',
      _ => 'put',
    };
    await _enqueue(
      'word',
      key,
      resolve ? 'resolve' : action,
      payload,
      force: resolve,
    );
  }

  Future<void> _captureExamples(String id) async {
    final state = await _state();
    if (!_options(state).examples) return;
    final links = await _read('SELECT * FROM learning_links WHERE vocab_id=?', [
      id,
    ]);
    final byId = {
      for (final link in links) link.read<String>('context_id'): link,
    };
    final retained = <String>{};
    final previous = links
        .map((link) => link.read<String>('object_key'))
        .toSet();
    final entry = await (db.select(
      db.vocabEntries,
    )..where((r) => r.id.equals(id))).getSingleOrNull();
    final word = entry == null ? null : SyncKeys.word(entry.lemma);
    await _clearSkip('example', id);
    await _write('DELETE FROM learning_links WHERE vocab_id=?', [id]);
    if (word != null) {
      final contexts = await db.vocabDao.getContextsForVocab(id);
      for (final context in contexts) {
        if (context.sentence.trim().isEmpty) continue;
        final old = byId[context.id];
        final book = context.bookId.isEmpty
            ? null
            : await db.booksDao.getBookById(context.bookId);
        final source = editionKey(book) ?? old?.readNullable<String>('source');
        final paragraph = context.paragraphId.isEmpty
            ? null
            : await db.readerDao.getParagraphById(context.paragraphId);
        final index = paragraph != null && paragraph.bookId == book?.id
            ? paragraph.index
            : source == old?.readNullable<String>('source')
            ? old?.readNullable<int>('paragraph')
            : null;
        final key = SyncKeys.example(word, source, index, context.sentence);
        final payload = <String, dynamic>{
          'word': word,
          'surface': context.surface.trim().isEmpty
              ? word.substring(3)
              : context.surface.trim(),
          'sentence': context.sentence,
          'sense': context.contextSense,
          'origin': context.senseSource,
          'source': source,
          'paragraph': index,
        };
        if (!validPayload('example', key, payload)) {
          // Unsupported long text stays local. Never send a truncated quote or
          // silently turn an invalid edit into a remote deletion.
          await _skip('example', id);
          if (old != null) {
            final oldKey = old.read<String>('object_key');
            retained.add(oldKey);
            await _link(
              context.id,
              id,
              oldKey,
              old.readNullable<String>('source'),
              old.readNullable<int>('paragraph'),
            );
          }
          continue;
        }
        if (retained.add(key)) {
          await _link(context.id, id, key, source, index);
          await _enqueue('example', key, 'put', payload);
        }
      }
    }
    for (final key in previous.difference(retained)) {
      await _enqueue('example', key, 'delete', null);
    }
  }

  Future<void> _link(
    String context,
    String vocab,
    String key,
    String? source,
    int? paragraph,
  ) => _write(
    '''INSERT OR REPLACE INTO learning_links(context_id,vocab_id,object_key,source,paragraph)
                VALUES(?,?,?,?,?)''',
    [context, vocab, key, source, paragraph],
  );

  Future<void> _capturePosition(String id) async {
    if (!_options(await _state()).positions) return;
    final book = await db.booksDao.getBookById(id);
    if (book == null) return;
    final key = editionKey(book);
    final body = await _positionPayload(book);
    if (key == null || body == null || !validPayload('position', key, body)) {
      return _skip('position', id);
    }
    await _clearSkip('position', id);
    await _enqueue('position', key, 'put', body);
  }
}
