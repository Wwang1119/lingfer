import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../reader/domain/reading_mode.dart';
import '../../settings/data/reading_prefs.dart';
import '../data/books_stream.dart';

/// The continue card and navigation badge must agree with the reader before
/// the first open, including an explicit choice made on an older book.
final shelfModeProvider = Provider<ReadingMode>((ref) {
  final book = ref.watch(
    booksStreamProvider.select((rows) => rows.asData?.value.firstOrNull),
  );
  if (book == null) return ReadingMode.study;
  final fallback = ref.watch(
    readingPrefsProvider.select((prefs) => prefs.defaultReadingMode),
  );
  return ReadingMode.resolveForBook(book, newBookDefaultOverride: fallback);
});
