import '../../app/strings.dart';
import 'app_database.dart';
import 'tables.dart';

/// Joined projection of a vocabulary entry with its source book title, review
/// state, and all saved example contexts (`L1.2`).
class VocabWithSource {
  const VocabWithSource({
    required this.entry,
    required this.bookTitle,
    required this.bookExists,
    this.reviewState,
    this.contexts = const <VocabContext>[],
    this.liveBookTitlesById = const <String, String>{},
    this.profile,
  });

  final VocabEntry entry;
  final String bookTitle;
  final bool bookExists;
  final ReviewState? reviewState;
  final List<VocabContext> contexts;
  final Map<String, String> liveBookTitlesById;
  final VocabProfile? profile;

  bool get isMastered => entry.status == VocabStatus.mastered;

  /// Human-readable source book/paper title that preserves the saved snapshot
  /// even after the underlying book file is deleted (`L1.4`).
  String get displaySourceTitle {
    final primary = primaryContext;
    if (primary != null) return titleForContext(primary);
    return bookTitle;
  }

  VocabContext? get primaryContext {
    if (contexts.isEmpty) return null;
    for (final ctx in contexts) {
      if (ctx.isPrimary) return ctx;
    }
    return contexts.first;
  }

  VocabContext? contextForSource(String? sourceKey) {
    if (sourceKey != null && sourceKey.isNotEmpty) {
      for (final ctx in contexts) {
        if (ctx.bookId == sourceKey || sourceKeyForContext(ctx) == sourceKey) {
          return ctx;
        }
      }
    }
    return primaryContext;
  }

  String titleForContext(VocabContext ctx) {
    final live = liveBookTitlesById[ctx.bookId];
    if (live != null && live.trim().isNotEmpty) return live.trim();
    if (ctx.bookTitleSnapshot.trim().isNotEmpty) {
      return ctx.bookTitleSnapshot.trim();
    }
    if (ctx.bookId.isNotEmpty &&
        ctx.bookId == entry.bookId &&
        bookTitle.trim().isNotEmpty) {
      return bookTitle.trim();
    }
    return LingferStrings.deletedBookPlaceholder;
  }

  bool isBookLiveForContext(VocabContext ctx) {
    if (ctx.bookId.trim().isEmpty) return false;
    if (liveBookTitlesById.isNotEmpty) {
      return liveBookTitlesById.containsKey(ctx.bookId);
    }
    return ctx.bookId == entry.bookId && bookExists;
  }

  String sourceKeyForContext(VocabContext ctx) {
    if (ctx.bookId.trim().isNotEmpty) return ctx.bookId.trim();
    final snap = ctx.bookTitleSnapshot.trim();
    return snap.isNotEmpty ? 'title:$snap' : '';
  }

  Set<String> get allSourceKeys {
    final out = <String>{};
    for (final ctx in contexts) {
      final k = sourceKeyForContext(ctx);
      if (k.isNotEmpty) out.add(k);
    }
    if (out.isEmpty && entry.bookId.trim().isNotEmpty) {
      out.add(entry.bookId.trim());
    }
    return out;
  }
}
