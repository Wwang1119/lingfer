import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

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
    this.onBrowseCatalog,
    this.onOpenAddMenu,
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
  final VoidCallback? onBrowseCatalog;
  final VoidCallback? onOpenAddMenu;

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

  Widget _buildFilterAndSortRow(LingferPalette palette) {
    return Row(
      children: <Widget>[
        Expanded(
          child: LingferEditorialSegmentedBar<BookshelfFilter>(
            value: filter,
            items: const <EditorialSegmentItem<BookshelfFilter>>[
              EditorialSegmentItem(
                value: BookshelfFilter.all,
                label: LingferStrings.shelfFilterAll,
              ),
              EditorialSegmentItem(
                value: BookshelfFilter.imported,
                label: LingferStrings.shelfFilterImported,
              ),
              EditorialSegmentItem(
                value: BookshelfFilter.catalog,
                label: LingferStrings.shelfFilterCatalog,
              ),
            ],
            onChanged: onFilterChanged,
          ),
        ),
        const SizedBox(width: LingferTokens.space8),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onCycleSort,
          child: Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 11),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: palette.divider, width: 0.8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  CupertinoIcons.arrow_up_arrow_down,
                  size: 13,
                  color: palette.inkSecondary,
                ),
                const SizedBox(width: 4),
                Text(
                  _sortLabel,
                  style: TextStyle(
                    color: palette.ink,
                    fontSize: LingferTokens.fontSizeCaption - 0.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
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
    final heroDueCount =
        ReadingMode.resolveForBook(allBooks.first) == ReadingMode.study
            ? dueReviewCount
            : 0;

    return CustomScrollView(
      primary: true,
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
            child: _buildFilterAndSortRow(palette),
          ),
        ),
        if (visible.isEmpty)
          SliverToBoxAdapter(
            child: _FilteredEmptyDiscoveryState(
              filter: filter,
              palette: palette,
              onBrowseCatalog: onBrowseCatalog,
              onOpenAddMenu: onOpenAddMenu,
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
              (context, index) => _ShelfBookGridItem(
                book: visible[index],
                palette: palette,
                onOpenBook: () => onOpenBook(visible[index]),
                onManageBook: () => onManageBook(visible[index]),
              ),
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

class _FilteredEmptyDiscoveryState extends StatelessWidget {
  const _FilteredEmptyDiscoveryState({
    required this.filter,
    required this.palette,
    this.onBrowseCatalog,
    this.onOpenAddMenu,
  });

  final BookshelfFilter filter;
  final LingferPalette palette;
  final VoidCallback? onBrowseCatalog;
  final VoidCallback? onOpenAddMenu;

  @override
  Widget build(BuildContext context) {
    final isCatalogFilter = filter == BookshelfFilter.catalog;
    final actionCallback = isCatalogFilter ? onBrowseCatalog : onOpenAddMenu;
    final actionLabel = isCatalogFilter
        ? LingferStrings.emptyFilterBrowseCatalogAction
        : LingferStrings.emptyFilterAddImportAction;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: LingferTokens.space32),
      child: Column(
        children: <Widget>[
          Text(
            LingferStrings.emptyFilterMessage,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: palette.inkSecondary,
              fontSize: LingferTokens.fontSizeCaption,
            ),
          ),
          if (actionCallback != null) ...<Widget>[
            const SizedBox(height: LingferTokens.space12),
            CupertinoButton(
              key: const Key('p1_empty_filter_discovery_action'),
              padding: const EdgeInsets.symmetric(
                horizontal: LingferTokens.space16,
                vertical: LingferTokens.space8,
              ),
              minimumSize: const Size(48, 38),
              onPressed: actionCallback,
              child: Text(
                '$actionLabel ›',
                style: TextStyle(
                  color: palette.brand,
                  fontSize: LingferTokens.fontSizeCaption + 1,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ShelfBookGridItem extends StatelessWidget {
  const _ShelfBookGridItem({
    required this.book,
    required this.palette,
    required this.onOpenBook,
    required this.onManageBook,
  });

  final Book book;
  final LingferPalette palette;
  final VoidCallback onOpenBook;
  final VoidCallback onManageBook;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        onOpenBook();
      },
      onLongPress: () {
        HapticFeedback.mediumImpact();
        onManageBook();
      },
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
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  book.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: LingferTokens.bodySerifFamily,
                    fontFamilyFallback: LingferTokens.displaySerifFallback,
                    color: palette.ink,
                    fontSize: LingferTokens.fontSizeCaption + 0.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.1,
                  ),
                ),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  onManageBook();
                },
                child: Padding(
                  padding: const EdgeInsets.only(left: 6, top: 2, bottom: 2),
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
  }
}
