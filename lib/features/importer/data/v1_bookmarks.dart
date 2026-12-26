import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/books_dao.dart';
import '../../../core/db/reader_dao.dart';
import 'v1_migration_models.dart';

const _completedKey = 'lingfer.v2.legacy_bookmarks_v6';

/// 1.2.9 saved screen pages and chunks, not source text offsets. Preserve all
/// positions (including index zero) and let the reader confirm the new anchor.
Future<void> restoreLegacyBookmarks({
  required ReaderDao reader,
  required SharedPreferences prefs,
  required String bookId,
  required Iterable<String> stableKeys,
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
        marks[id] = ReadingBookmarksCompanion.insert(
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
  required BooksDao? books,
  required ReaderDao? reader,
  required SharedPreferences? prefs,
}) async {
  if (prefs == null ||
      books == null ||
      reader == null ||
      prefs.getBool(_completedKey) == true) {
    return;
  }
  final shelf = parseV1ShelfEntries(prefs);
  final existing = await books.getAllBooks();
  final links = <String, Set<String>>{};
  for (final item in ledger.succeededBooks.entries) {
    if (!existing.any((b) => b.id == item.value)) continue;
    for (final old in shelf) {
      if (item.key == 'asset:${old.locator}' ||
          item.key == old.locator ||
          (old.source != 'asset' &&
              p.basename(old.locator) == p.basename(item.key))) {
        (links[old.stableKey] ??= {}).add(item.value);
      }
    }
  }
  for (final entry in links.entries) {
    if (entry.value.length != 1) continue;
    await restoreLegacyBookmarks(
      reader: reader,
      prefs: prefs,
      bookId: entry.value.single,
      stableKeys: [entry.key],
    );
  }
  await prefs.setBool(_completedKey, true);
}
