import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/notebook_rows.dart';
import '../../../core/db/providers.dart';
import '../../../core/db/vocab_dao.dart';
import '../domain/vocab_notebook.dart';
import 'review_schedule.dart';

final notebookProvider = StreamProvider.autoDispose<VocabNotebook>(
  (ref) => ref.watch(vocabDaoProvider).watchNotebook().map(VocabNotebook.new),
);

final notebookSourcesProvider = Provider.autoDispose<List<VocabSourceBucket>>((
  ref,
) {
  ref.watch(dueReviewCountStreamProvider);
  final index = ref.watch(notebookProvider).asData?.value;
  return index?.sources(ref.watch(reviewClockProvider)()) ?? const [];
});

final notebookMatchesProvider = StreamProvider.autoDispose
    .family<NotebookHits, String>(
      (ref, query) => ref.watch(vocabDaoProvider).watchNotebookMatches(query),
    );

final notebookCardProvider = StreamProvider.autoDispose
    .family<VocabWithSource?, String>(
      (ref, id) => ref.watch(vocabDaoProvider).watchCard(id),
    );
