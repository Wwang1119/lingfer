import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/learning_sync/domain/learning_scope.dart';
import 'app_database.dart';
import 'books_dao.dart';
import 'reader_dao.dart';
import 'vocab_dao.dart';

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final profile = ref.watch(activeProfileProvider);
  final db = profile == null
      ? AppDatabase()
      : ref.watch(learningProfilesProvider).open(profile);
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
