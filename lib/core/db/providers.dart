import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_database.dart';
import 'books_dao.dart';
import 'reader_dao.dart';
import 'vocab_dao.dart';

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final booksDaoProvider = Provider<BooksDao>(
  (ref) => ref.watch(appDatabaseProvider).booksDao,
);

final readerDaoProvider = Provider<ReaderDao>(
  (ref) => ref.watch(appDatabaseProvider).readerDao,
);

final vocabDaoProvider = Provider<VocabDao>(
  (ref) => ref.watch(appDatabaseProvider).vocabDao,
);
