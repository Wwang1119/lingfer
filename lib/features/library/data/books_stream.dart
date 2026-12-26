import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/providers.dart';

/// The catalogue and the shelf should agree about existing local copies.
final booksStreamProvider = StreamProvider<List<Book>>(
  (ref) => ref.watch(booksDaoProvider).watchAllBooks(),
);
