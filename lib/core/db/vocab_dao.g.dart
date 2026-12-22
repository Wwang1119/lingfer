// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'vocab_dao.dart';

// ignore_for_file: type=lint
mixin _$VocabDaoMixin on DatabaseAccessor<AppDatabase> {
  $KnownWordsTable get knownWords => attachedDatabase.knownWords;
  $VocabEntriesTable get vocabEntries => attachedDatabase.vocabEntries;
  $VocabContextsTable get vocabContexts => attachedDatabase.vocabContexts;
  $VocabProfilesTable get vocabProfiles => attachedDatabase.vocabProfiles;
  $ReviewStatesTable get reviewStates => attachedDatabase.reviewStates;
  $AiCacheTable get aiCache => attachedDatabase.aiCache;
  $BooksTable get books => attachedDatabase.books;
  $ParagraphsTable get paragraphs => attachedDatabase.paragraphs;
  VocabDaoManager get managers => VocabDaoManager(this);
}

class VocabDaoManager {
  final _$VocabDaoMixin _db;
  VocabDaoManager(this._db);
  $$KnownWordsTableTableManager get knownWords =>
      $$KnownWordsTableTableManager(_db.attachedDatabase, _db.knownWords);
  $$VocabEntriesTableTableManager get vocabEntries =>
      $$VocabEntriesTableTableManager(_db.attachedDatabase, _db.vocabEntries);
  $$VocabContextsTableTableManager get vocabContexts =>
      $$VocabContextsTableTableManager(_db.attachedDatabase, _db.vocabContexts);
  $$VocabProfilesTableTableManager get vocabProfiles =>
      $$VocabProfilesTableTableManager(_db.attachedDatabase, _db.vocabProfiles);
  $$ReviewStatesTableTableManager get reviewStates =>
      $$ReviewStatesTableTableManager(_db.attachedDatabase, _db.reviewStates);
  $$AiCacheTableTableManager get aiCache =>
      $$AiCacheTableTableManager(_db.attachedDatabase, _db.aiCache);
  $$BooksTableTableManager get books =>
      $$BooksTableTableManager(_db.attachedDatabase, _db.books);
  $$ParagraphsTableTableManager get paragraphs =>
      $$ParagraphsTableTableManager(_db.attachedDatabase, _db.paragraphs);
}
