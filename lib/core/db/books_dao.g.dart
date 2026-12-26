// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'books_dao.dart';

// ignore_for_file: type=lint
mixin _$BooksDaoMixin on DatabaseAccessor<AppDatabase> {
  $BooksTable get books => attachedDatabase.books;
  $ChaptersTable get chapters => attachedDatabase.chapters;
  $ParagraphsTable get paragraphs => attachedDatabase.paragraphs;
  $HighlightsTable get highlights => attachedDatabase.highlights;
  $ReadingBookmarksTable get readingBookmarks =>
      attachedDatabase.readingBookmarks;
  BooksDaoManager get managers => BooksDaoManager(this);
}

class BooksDaoManager {
  final _$BooksDaoMixin _db;
  BooksDaoManager(this._db);
  $$BooksTableTableManager get books =>
      $$BooksTableTableManager(_db.attachedDatabase, _db.books);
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
