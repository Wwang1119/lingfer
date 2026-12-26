// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'reader_dao.dart';

// ignore_for_file: type=lint
mixin _$ReaderDaoMixin on DatabaseAccessor<AppDatabase> {
  $ChaptersTable get chapters => attachedDatabase.chapters;
  $ParagraphsTable get paragraphs => attachedDatabase.paragraphs;
  $HighlightsTable get highlights => attachedDatabase.highlights;
  $ReadingBookmarksTable get readingBookmarks =>
      attachedDatabase.readingBookmarks;
  ReaderDaoManager get managers => ReaderDaoManager(this);
}

class ReaderDaoManager {
  final _$ReaderDaoMixin _db;
  ReaderDaoManager(this._db);
  $$ChaptersTableTableManager get chapters =>
      $$ChaptersTableTableManager(_db.attachedDatabase, _db.chapters);
  $$ParagraphsTableTableManager get paragraphs =>
      $$ParagraphsTableTableManager(_db.attachedDatabase, _db.paragraphs);
  $$HighlightsTableTableManager get highlights =>
      $$HighlightsTableTableManager(_db.attachedDatabase, _db.highlights);
  $$ReadingBookmarksTableTableManager get readingBookmarks =>
      $$ReadingBookmarksTableTableManager(
        _db.attachedDatabase,
        _db.readingBookmarks,
      );
}
