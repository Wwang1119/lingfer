part of 'learning_journal.dart';

extension JournalApply on LearningJournal {
  Future<void> applyPage(
    String generation,
    String oldCursor,
    SyncPage page,
  ) => db.transaction(() async {
    await _checkActive(generation);
    final state = await _state();
    if (state.read<String>('cursor') != oldCursor) throw SyncFailure.stopped;
    final options = _options(state);
    for (final remote in page.changes) {
      if (!options.allows(remote.kind)) throw SyncFailure.stopped;
      final key = remote.key;
      final previous = await _version(key);
      final revision = previous?.read<int>('revision') ?? 0;
      if (revision > remote.revision) continue;
      final pending = await _tail(key);
      final conflict = await _one(
        'SELECT * FROM learning_conflicts WHERE object_key=?',
        [key],
      );
      if (conflict != null &&
          _snapshot(conflict) != null &&
          _snapshot(conflict)!.revision > remote.revision) {
        continue;
      }
      if (conflict != null) {
        await _conflict(
          key,
          remote.kind,
          conflict.read<String>('reason'),
          remote,
        );
        continue;
      }
      final previousBody = _payload(previous?.readNullable<String>('payload'));
      if (revision == remote.revision && _same(previousBody, remote.payload)) {
        continue;
      }
      if (pending != null) {
        // An edit committed during the HTTP round trip is never overwritten.
        await _conflict(
          key,
          remote.kind,
          pending.read<String>('action'),
          remote,
        );
        continue;
      }
      if (remote.kind == 'position' && remote.payload != null) {
        final book = await _book(remote.key);
        if (book == null ||
            !_same(await _positionPayload(book), remote.payload)) {
          await _conflict(key, 'position', 'position', remote);
          continue;
        }
      } else if (remote.kind == 'word' &&
          (remote.payload == null || remote.payload!['state'] == 'known') &&
          await db.vocabDao.getVocabByLemma(key.substring(3)) != null) {
        // Keep local-only examples until the user has seen the remote deletion.
        await _conflict(key, 'word', 'delete', remote);
        continue;
      } else if (remote.kind == 'example' &&
          remote.payload == null &&
          await _one(
                'SELECT 1 FROM learning_links WHERE object_key=? LIMIT 1',
                [key],
              ) !=
              null) {
        // The parent and child tombstones can arrive on separate pages. A
        // linked sentence stays usable until the reader makes a decision.
        await _conflict(key, 'example', 'delete', remote);
        continue;
      } else {
        await _apply(remote);
      }
      await _remember(
        key,
        remote.kind,
        remote.revision,
        remote.sequence,
        remote.payload,
      );
    }
    // Persisting a cursor and applying its snapshots are one transaction.
    await _write('UPDATE learning_state SET cursor=?', [page.cursor]);
  });

  Future<void> _apply(SyncSnapshot change) async {
    switch (change.kind) {
      case 'word':
        await _applyWord(change);
      case 'example':
        await _applyExample(change);
      case 'position':
        await _acceptPosition(change);
      default:
        throw SyncFailure.malformed;
    }
  }

  Future<void> _applyWord(SyncSnapshot change) async {
    final lemma = change.key.substring(3);
    final data = change.payload;
    final entry = await db.vocabDao.getVocabByLemma(lemma);
    final profile = await db.vocabDao.getVocabProfile(lemma);
    final now = DateTime.now();
    if (data == null || data['state'] == 'learning') {
      await (db.delete(
        db.knownWords,
      )..where((t) => t.lemma.equals(lemma))).go();
    } else {
      await db
          .into(db.knownWords)
          .insertOnConflictUpdate(
            KnownWordsCompanion.insert(lemma: lemma, markedAt: now),
          );
    }
    if (data == null || data['state'] == 'known') {
      if (entry != null) {
        await (db.delete(
          db.vocabContexts,
        )..where((t) => t.vocabId.equals(entry.id))).go();
        await (db.delete(
          db.reviewStates,
        )..where((t) => t.vocabId.equals(entry.id))).go();
        await (db.delete(
          db.vocabEntries,
        )..where((t) => t.id.equals(entry.id))).go();
      }
      await _removeChildren(change.key);
    }
    if (data == null) {
      await (db.delete(db.vocabProfiles)..where(
            (t) =>
                t.profileId.equals('local') &
                t.language.equals('en') &
                t.lemma.equals(lemma),
          ))
          .go();
      return;
    }
    final status = data['state'] as String;
    final surface = data['surface'] as String;
    final learning = status == 'learning';
    final review = data['review'] as SyncMap?;
    final last = review?['last'] == null ? null : _local(review!['last']);
    String? id = status == 'known' ? null : entry?.id;
    if (status != 'known') {
      final card = id ?? _uuid.v4();
      id = card;
      if (entry == null) {
        final sense = dictionary?.call(lemma) ?? '';
        await db
            .into(db.vocabEntries)
            .insert(
              VocabEntriesCompanion.insert(
                id: card,
                lemma: lemma,
                surface: surface,
                sentence: '',
                bookId: '',
                paragraphId: '',
                dictSense: sense,
                contextSense: '',
                createdAt: now,
                senseSource: Value(sense.isEmpty ? 'none' : 'dictionary'),
                status: Value(learning ? 'learning' : 'mastered'),
                masteredAt: Value(learning ? null : now),
              ),
            );
      } else {
        await (db.update(
          db.vocabEntries,
        )..where((t) => t.id.equals(card))).write(
          VocabEntriesCompanion(
            status: Value(learning ? 'learning' : 'mastered'),
            masteredAt: Value(learning ? null : entry.masteredAt ?? now),
          ),
        );
      }
      if (review != null || learning) {
        await db
            .into(db.reviewStates)
            .insertOnConflictUpdate(
              ReviewStatesCompanion.insert(
                vocabId: card,
                ease: (review?['ease'] as num?)?.toDouble() ?? 2.5,
                intervalDays: review?['interval'] as int? ?? 0,
                repetitions: review?['repetitions'] as int? ?? 0,
                dueAt: review == null ? now : _local(review['due']),
                lastReviewedAt: Value(last),
              ),
            );
      }
    }
    final days = (data['days'] as List).cast<String>();
    final origin = data['origin'] as String;
    await db
        .into(db.vocabProfiles)
        .insertOnConflictUpdate(
          VocabProfilesCompanion.insert(
            lemma: lemma,
            surface: Value(surface),
            legacyVocabId: Value(id),
            userState: Value(
              learning
                  ? 'saved'
                  : id == null
                  ? 'known'
                  : 'mastered',
            ),
            lastAction: Value(
              learning
                  ? 'save'
                  : origin == 'algorithm'
                  ? 'auto_master'
                  : 'known',
            ),
            stateSource: Value(origin),
            stateUpdatedAt: Value(now),
            recentLookupDays: Value(days.join(',')),
            lastLookupDay: Value(days.lastOrNull ?? ''),
            lastReviewedAt: Value(last),
            lastReviewOutcome: Value(review?['outcome'] as String? ?? 'none'),
            recentFirstAttemptLapses: Value(data['lapses'] as int),
            revision: Value((profile?.revision ?? 0) + 1),
          ),
        );
    if (id != null) {
      final deferred = await _read(
        'SELECT * FROM learning_deferred WHERE object_key>=? AND object_key<?',
        ['${change.key}@', '${change.key}A'],
      );
      for (final row in deferred) {
        await _applyExample(_snapshot(row)!);
      }
    }
  }

  Future<void> _applyExample(SyncSnapshot change) async {
    final key = change.key;
    final data = change.payload;
    final link = await _one('SELECT * FROM learning_links WHERE object_key=?', [
      key,
    ]);
    final entry = await db.vocabDao.getVocabByLemma(
      key.split('@').first.substring(3),
    );
    await _write('DELETE FROM learning_deferred WHERE object_key=?', [key]);
    if (data == null) {
      if (link != null) {
        final id = link.read<String>('context_id');
        await (db.delete(db.vocabContexts)..where((t) => t.id.equals(id))).go();
        await _write('DELETE FROM learning_links WHERE object_key=?', [key]);
        if (entry != null) await _choosePrimary(entry.id);
      }
      return;
    }
    if (entry == null) {
      // A word may have a newer sequence than its examples. Store them durably
      // even when the matching parent arrives on a later page or after restart.
      await _write('INSERT OR REPLACE INTO learning_deferred VALUES(?,?)', [
        key,
        jsonEncode(change.toJson()),
      ]);
      return;
    }
    final source = data['source'] as String?, index = data['paragraph'] as int?;
    final book = await _book(source);
    final p = book == null || index == null
        ? null
        : await _atIndex(book.id, index);
    final sentence = data['sentence'] as String;
    final contexts = await db.vocabDao.getContextsForVocab(entry.id);
    final prior = contexts
        .where((c) => c.id == link?.read<String>('context_id'))
        .firstOrNull;
    final id = prior?.id ?? _uuid.v4();
    await db
        .into(db.vocabContexts)
        .insertOnConflictUpdate(
          VocabContextsCompanion.insert(
            id: id,
            vocabId: entry.id,
            surface: data['surface'] as String,
            sentence: sentence,
            bookId: book?.id ?? prior?.bookId ?? '',
            paragraphId: p != null && p.content.contains(sentence)
                ? p.id
                : prior?.paragraphId ?? '',
            bookTitleSnapshot: Value(
              book?.title ?? prior?.bookTitleSnapshot ?? '',
            ),
            contextSense: data['sense'] as String,
            senseSource: Value(data['origin'] as String),
            isPrimary: Value(prior?.isPrimary ?? contexts.isEmpty),
            createdAt: prior?.createdAt ?? DateTime.now(),
          ),
        );
    await _link(id, entry.id, key, source, index);
    await _choosePrimary(entry.id);
  }

  Future<void> _choosePrimary(String card) async {
    final contexts = await db.vocabDao.getContextsForVocab(card);
    final first = contexts.firstOrNull;
    if (first != null && !first.isPrimary) {
      await (db.update(db.vocabContexts)..where((c) => c.id.equals(first.id)))
          .write(const VocabContextsCompanion(isPrimary: Value(true)));
    }
    await (db.update(db.vocabEntries)..where((c) => c.id.equals(card))).write(
      VocabEntriesCompanion(
        surface: first == null ? const Value.absent() : Value(first.surface),
        sentence: Value(first?.sentence ?? ''),
        bookId: Value(first?.bookId ?? ''),
        paragraphId: Value(first?.paragraphId ?? ''),
        contextSense: Value(first?.contextSense ?? ''),
        senseSource: Value(first?.senseSource ?? 'none'),
      ),
    );
  }
}
