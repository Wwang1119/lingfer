import '../../../core/books/catalog_editions.dart';
import '../../../core/db/app_database.dart';

enum BookshelfFilter { all, imported, catalog }

enum BookshelfSort { recentRead, recentAdded, titleAz }

List<Book> filterAndSortBooks({
  required List<Book> books,
  required BookshelfFilter filter,
  required BookshelfSort sort,
}) {
  final filtered = books.where((b) {
    switch (filter) {
      case BookshelfFilter.all:
        return true;
      case BookshelfFilter.catalog:
        return isCuratedCatalogBook(b);
      case BookshelfFilter.imported:
        return !isCuratedCatalogBook(b);
    }
  }).toList();

  filtered.sort((a, b) {
    switch (sort) {
      case BookshelfSort.recentRead:
        final aRead = a.lastOpenedAt ?? a.addedAt;
        final bRead = b.lastOpenedAt ?? b.addedAt;
        return bRead.compareTo(aRead);
      case BookshelfSort.recentAdded:
        return b.addedAt.compareTo(a.addedAt);
      case BookshelfSort.titleAz:
        return a.title.toLowerCase().compareTo(b.title.toLowerCase());
    }
  });
  return filtered;
}
