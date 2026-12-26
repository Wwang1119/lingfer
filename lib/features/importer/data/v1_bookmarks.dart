import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/books_dao.dart';
import '../../../core/db/reader_dao.dart';
import '../../../core/storage/preference_write.dart';
import 'v1_migration_history.dart';
import 'v1_migration_models.dart';
import 'v1_text_anchors.dart';

const _completedKey = 'lingfer.v2.legacy_bookmarks_v6';

/// 1.2.9 saved screen pages and chunks, not source text offsets. Preserve all
/// positions (including index zero) and let the reader confirm the new anchor.
Future<void> restoreLegacyBookmarks({
  required ReaderDao reader,
  required SharedPreferences prefs,
  required String bookId,
  required Iterable<String> stableKeys,
  Map<int, LegacyAnchor> anchors = const {},
  bool preserveUnknownProgress = false,
}) async {
  final marks = <String, ReadingBookmarksCompanion>{};
  for (final unit in ['chunk', 'page']) {
    for (final key in stableKeys) {
      void remember(Object? index, Object? time) {
        if (index is! int || index < 0) return;
        final id = 'v1:$bookId:$unit:$index';
        final millis = time is int && time >= 0 && time <= 8640000000000000
            ? time
            : 0;
        if (millis == 0 && marks.containsKey(id)) return;
        final location = unit == 'chunk' ? anchors[index] : null;
        marks[id] = ReadingBookmarksCompanion.insert(
          paragraphId: Value(location?.paragraphId),
          textOffset: Value(location?.offset ?? 0),
          excerpt: Value(location?.excerpt ?? ''),
          id: id,
          bookId: bookId,
          legacyUnit: Value(unit),
          legacyIndex: Value(index),
          createdAt: DateTime.fromMillisecondsSinceEpoch(millis),
        );
      }

      remember(prefs.get('bookmark_${unit}_$key'), null);
      final raw = prefs.get('bookmarks_${unit}_$key');
      if (raw is! String || raw.isEmpty) continue;
      try {
        final list = jsonDecode(raw);
        if (list is! List) continue;
        for (final item in list) {
          if (item is Map) remember(item['i'], item['t']);
        }
      } on FormatException {
        // Keep the original preferences and still process the other layout.
      }
    }
  }
  // A horizontal page depends on the original viewport and type size.
  // Preserve distinct resume points without pretending they are paragraphs.
  final keys = prefs.getKeys();
  for (final key in stableKeys) {
    void unresolved(String unit, Object? index) {
      if (index is! int ||
          index < 0 ||
          marks.containsKey('v1:$bookId:$unit:$index')) {
        return;
      }
      final label = unit == 'chunk' ? 'resumeChunk' : 'resumePage';
      final id = 'v1:$bookId:$label:$index';
      marks[id] = ReadingBookmarksCompanion.insert(
        id: id,
        bookId: bookId,
        legacyUnit: Value(label),
        legacyIndex: Value(index),
        createdAt: DateTime.fromMillisecondsSinceEpoch(0),
      );
    }

    if (preserveUnknownProgress) {
      final index = prefs.get('progress_topChunk_$key');
      if (index is int && index > 0 && !anchors.containsKey(index)) {
        unresolved('chunk', index);
      }
    }
    final prefix = 'progress_page_${key}_';
    for (final name in keys.where((s) => s.startsWith(prefix))) {
      final suffix = name.substring(prefix.length);
      if (RegExp(r'^p(?:0|_\d+)$').hasMatch(suffix)) {
        unresolved('page', prefs.get(name));
      }
    }
  }
  if (marks.isEmpty) return;
  await reader.transaction(() async {
    for (final mark in marks.values) {
      await reader.insertBookmark(mark);
    }
  });
}

/// Upgrade users who already ran the old migration without replaying book
/// imports, resetting current progress, or bringing deleted books back.
Future<void> backfillCompletedBookmarks({
  required V1MigrationLedger ledger,
  Future<int> Function(String id, List<String> keys)? restoreRealKeys,
  required BooksDao? books,
  required ReaderDao? reader,
  required SharedPreferences? prefs,
}) async {
  if (prefs == null ||
      books == null ||
      reader == null ||
      prefs.get(_completedKey) == true) {
    return;
  }
  final shelf = parseV1ShelfEntries(prefs);
  final existing = await books.getAllBooks();
  final links = <String, Set<String>>{};
  final actualKeys = {
    for (final entry in shelf)
      if (entry.stableKeys.length > 1 ||
          entry.levelName == 'zhongkao' ||
          entry.levelName == 'gaokao')
        entry.stableKey,
  };
  final sources = <String, Set<String>>{};
  final keysBySource = <String, Set<String>>{};
  for (final item in shelf) {
    final source = item.source == 'asset'
        ? 'asset:${item.locator}'
        : V1MigrationHistory.source(item.locator);
    (keysBySource[source] ??= {}).addAll(item.stableKeys);
    for (final key in item.stableKeys) {
      (sources[key] ??= {}).add(item.locator);
    }
  }
  final ids = existing.map((book) => book.id).toSet();
  for (final item in ledger.succeededBooks.entries) {
    if (!ids.contains(item.value)) continue;
    final source = V1MigrationHistory.source(item.key);
    for (final key in keysBySource[source] ?? const <String>{}) {
      (links[key] ??= {}).add(item.value);
    }
  }
  final grouped = <String, List<String>>{};
  for (final entry in links.entries) {
    if (entry.value.length != 1 || sources[entry.key]?.length != 1) continue;
    if (restoreRealKeys != null && actualKeys.contains(entry.key)) {
      (grouped[entry.value.single] ??= []).add(entry.key);
      continue;
    }
    await restoreLegacyBookmarks(
      reader: reader,
      prefs: prefs,
      bookId: entry.value.single,
      stableKeys: [entry.key],
    );
  }
  for (final entry in grouped.entries) {
    await restoreRealKeys!(entry.key, entry.value);
  }
  await writePreferenceChecked(prefs, () => prefs.setBool(_completedKey, true));
}
