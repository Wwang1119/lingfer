part of 'learning_journal.dart';

class LearningConflict {
  const LearningConflict(
    this.key,
    this.kind,
    this.reason,
    this.remote,
    this.pending,
  );
  final String key;
  final String kind;
  final String reason;
  final SyncSnapshot? remote;
  final int pending;
  bool get review => reason == 'review';
}

extension JournalApply on LearningJournal {
  Future<List<LearningConflict>> conflicts({int limit = 40}) async {
    final rows = await _read(
      '''SELECT c.*, (SELECT COUNT(*) FROM learning_pending p
      WHERE p.object_key=c.object_key) AS pending FROM learning_conflicts c WHERE $_visible
      ORDER BY CASE WHEN kind='word' THEN 0 ELSE 1 END, rowid LIMIT ?''',
      [limit],
    );
    return [
      for (final row in rows)
        LearningConflict(
          row.read<String>('object_key'),
          row.read<String>('kind'),
          row.read<String>('reason'),
          _snapshot(row),
          row.read<int>('pending'),
        ),
    ];
  }

  SyncSnapshot? _snapshot(QueryRow row) {
    final raw = row.readNullable<String>('snapshot');
    return raw == null ? null : SyncSnapshot.parse(jsonDecode(raw));
  }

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
          remote.payload == null &&
          await db.vocabDao.getVocabByLemma(key.substring(3)) != null) {
        // Keep local-only examples until the user has seen the remote deletion.
        await _conflict(key, 'word', 'delete', remote);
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
    if (data == null) {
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
      await (db.delete(db.vocabProfiles)..where(
            (t) =>
                t.profileId.equals('local') &
                t.language.equals('en') &
                t.lemma.equals(lemma),
          ))
          .go();
      await _removeChildren(change.key);
      return;
    }
    final status = data['state'] as String;
    final surface = data['surface'] as String;
    final learning = status == 'learning';
    final review = data['review'] as SyncMap?;
    final last = review?['last'] == null ? null : _local(review!['last']);
    String? id = entry?.id;
    if (status != 'known' || id != null) {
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

  /// Resolve against exactly the snapshot that was displayed. A different
  /// revision appearing while this dialog is open requires a fresh decision.
  Future<void> resolve(LearningConflict item, {required bool keepLocal}) =>
      db.transaction(() async {
        final row = await _one(
          'SELECT * FROM learning_conflicts WHERE object_key=?',
          [item.key],
        );
        if (row == null ||
            _snapshot(row)?.revision != item.remote?.revision ||
            row.read<String>('reason') != item.reason ||
            !_options(await _state()).allows(item.kind)) {
          throw const SyncFailure('conflict_changed', '记录已更新，重新检查后再选择。');
        }
        final remote = _snapshot(row);
        final key = item.key;
        final tail = await _tail(key);
        final count = await _one(
          'SELECT COUNT(*) AS n FROM learning_pending WHERE object_key=?',
          [key],
        );
        if (count!.read<int>('n') != item.pending) throw SyncFailure.stopped;
        if (keepLocal && item.review) {
          throw const SyncFailure('review', '同一轮复习只能计入一次，请采用已确认的复习计划。');
        }
        var local = await _latestPayload(key);
        if (item.kind == 'position' && keepLocal) {
          final book = await _book(key);
          local = book == null ? null : await _positionPayload(book);
          if (local == null) {
            throw const SyncFailure('missing', '请先导入相同版本的文件并在本机阅读。');
          }
        }
        if (!keepLocal && remote == null && item.kind != 'example') {
          throw SyncFailure.malformed;
        }
        await _write('DELETE FROM learning_conflicts WHERE object_key=?', [
          key,
        ]);
        await _write('DELETE FROM learning_pending WHERE object_key=?', [key]);
        if (remote != null) {
          await _remember(
            key,
            item.kind,
            remote.revision,
            remote.sequence,
            remote.payload,
          );
        }
        if (keepLocal) {
          if (local == null && tail == null && item.kind == 'word') {
            await _captureWord(key.substring(3), WordChange.save);
          } else {
            await _enqueue(
              item.kind,
              key,
              local == null ? 'delete' : 'resolve',
              local,
              force: true,
            );
          }
        } else if (remote != null) {
          await _apply(remote);
        } else {
          await _applyExample(
            SyncSnapshot(
              kind: 'example',
              key: key,
              revision: 0,
              sequence: 0,
              action: 'delete',
              payload: null,
            ),
          );
        }
      });
}
