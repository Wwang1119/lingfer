import 'package:flutter/cupertino.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/app_database.dart';
import '../../../shared/widgets/widgets.dart';
import '../../reader/domain/reading_mode.dart';
import 'bookshelf_sheets.dart';
import 'continue_reading_card.dart';

class LibraryStatusBanners extends StatelessWidget {
  const LibraryStatusBanners({
    required this.scanProgressText,
    required this.migratedCount,
    required this.errorBanner,
    required this.onCancelScan,
    super.key,
  });

  final String? scanProgressText;
  final int migratedCount;
  final String? errorBanner;
  final VoidCallback onCancelScan;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (scanProgressText != null) ...<Widget>[
          const SizedBox(height: LingferTokens.space12),
          LingferSurfaceCard(
            padding: const EdgeInsets.all(LingferTokens.space12),
            child: Row(
              children: <Widget>[
                const CupertinoActivityIndicator(),
                const SizedBox(width: LingferTokens.space12),
                Expanded(child: Text(scanProgressText!)),
                CupertinoButton(
                  padding: EdgeInsets.zero,
                  onPressed: onCancelScan,
                  child: const Text(LingferStrings.cancel),
                ),
              ],
            ),
          ),
        ],
        if (migratedCount > 0) ...<Widget>[
          const SizedBox(height: LingferTokens.space12),
          LingferSurfaceCard(
            padding: const EdgeInsets.all(LingferTokens.space12),
            child: Text(
              LingferStrings.migratedBooksBanner(migratedCount),
              style: TextStyle(
                color: palette.brand,
                fontSize: LingferTokens.fontSizeCaption,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
        if (errorBanner != null) ...<Widget>[
          const SizedBox(height: LingferTokens.space12),
          LingferSurfaceCard(
            padding: const EdgeInsets.all(LingferTokens.space12),
            child: Text(
              errorBanner!,
              style: TextStyle(
                color: palette.danger,
                fontSize: LingferTokens.fontSizeCaption,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class PopulatedBookshelfView extends StatelessWidget {
  const PopulatedBookshelfView({
    required this.allBooks,
    required this.filter,
    required this.sort,
    required this.dueReviewCount,
    required this.onFilterChanged,
    required this.onCycleSort,
    required this.onOpenBook,
    required this.onManageBook,
    required this.onOpenReview,
    super.key,
  });

  final List<Book> allBooks;
  final BookshelfFilter filter;
  final BookshelfSort sort;
  final int dueReviewCount;
  final ValueChanged<BookshelfFilter> onFilterChanged;
  final VoidCallback onCycleSort;
  final ValueChanged<Book> onOpenBook;
  final ValueChanged<Book> onManageBook;
  final VoidCallback onOpenReview;

  String get _sortLabel {
    switch (sort) {
      case BookshelfSort.recentRead:
        return LingferStrings.shelfSortRecentRead;
      case BookshelfSort.recentAdded:
        return LingferStrings.shelfSortRecentAdded;
      case BookshelfSort.titleAz:
        return LingferStrings.shelfSortTitle;
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final screenW = MediaQuery.sizeOf(context).width;
    final columns = screenW < 380
        ? 2
        : (screenW >= 860 ? 5 : (screenW >= 600 ? 4 : 3));
    final aspect = screenW < 380 ? 0.62 : 0.56;
    final visible = filterAndSortBooks(
      books: allBooks,
      filter: filter,
      sort: sort,
    );

    final topBookMode = ReadingMode.resolveForBook(allBooks.first);
    final heroDueCount =
        topBookMode == ReadingMode.study ? dueReviewCount : 0;

    return CustomScrollView(
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(bottom: LingferTokens.space16),
            child: ContinueReadingCard(
              book: allBooks.first,
              dueReviewCount: heroDueCount,
              onOpenBook: () => onOpenBook(allBooks.first),
              onOpenReview: onOpenReview,
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(bottom: LingferTokens.space16),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: CupertinoSlidingSegmentedControl<BookshelfFilter>(
                    groupValue: filter,
                    children: const <BookshelfFilter, Widget>{
                      BookshelfFilter.all: Text(LingferStrings.shelfFilterAll),
                      BookshelfFilter.imported:
                          Text(LingferStrings.shelfFilterImported),
                      BookshelfFilter.catalog:
                          Text(LingferStrings.shelfFilterCatalog),
                    },
                    onValueChanged: (val) {
                      if (val != null) onFilterChanged(val);
                    },
                  ),
                ),
                const SizedBox(width: LingferTokens.space8),
                CupertinoButton(
                  padding: const EdgeInsets.symmetric(
                    horizontal: LingferTokens.space8,
                  ),
                  minimumSize: const Size(48, 36),
                  onPressed: onCycleSort,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        CupertinoIcons.arrow_up_arrow_down,
                        size: 14,
                        color: palette.inkSecondary,
                      ),
                      const SizedBox(width: LingferTokens.space4),
                      Text(
                        _sortLabel,
                        style: TextStyle(
                          color: palette.inkSecondary,
                          fontSize: LingferTokens.fontSizeCaption,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (visible.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(vertical: LingferTokens.space32),
              child: Text(
                LingferStrings.emptyFilterMessage,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: palette.inkSecondary,
                  fontSize: LingferTokens.fontSizeCaption,
                ),
              ),
            ),
          )
        else
          SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisSpacing: LingferTokens.space16,
              crossAxisSpacing: LingferTokens.space16,
              childAspectRatio: aspect,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final book = visible[index];
                return GestureDetector(
                  onTap: () => onOpenBook(book),
                  onLongPress: () => onManageBook(book),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: GeneratedBookCover(
                          title: book.title,
                          author: book.author,
                          coverPath: book.coverPath,
                          sourceType: book.sourceType,
                        ),
                      ),
                      const SizedBox(height: LingferTokens.space8),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              book.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: palette.ink,
                                fontSize: LingferTokens.fontSizeCaption,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => onManageBook(book),
                            child: Padding(
                              padding: const EdgeInsets.only(
                                left: LingferTokens.space4,
                              ),
                              child: Icon(
                                CupertinoIcons.ellipsis,
                                size: 15,
                                color: palette.inkSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
              childCount: visible.length,
            ),
          ),
        SliverToBoxAdapter(
          child: SizedBox(height: LingferTokens.floatingNavClearance(context)),
        ),
      ],
    );
  }
}
