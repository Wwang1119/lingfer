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

export 'library_status_banners.dart' show LibraryStatusBanners;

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

  Widget _buildFilterAndSortRow(LingferPalette palette, int count) {
    final filters = LingferEditorialSegmentedBar<BookshelfFilter>(
      height: 46,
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
    );
    final sortButton = Semantics(
      button: true,
      label: '切换排序，当前$_sortLabel',
      excludeSemantics: true,
      onTap: onCycleSort,
      child: GestureDetector(
        key: const Key('shelf_change_sort'),
        behavior: HitTestBehavior.opaque,
        onTap: onCycleSort,
        child: Container(
          constraints: const BoxConstraints(minHeight: 46),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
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
                size: 14,
                color: palette.inkSecondary,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  _sortLabel,
                  style: TextStyle(
                    color: palette.ink,
                    fontSize: LingferTokens.fontSizeCaption - 0.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, bounds) {
        final text = MediaQuery.textScalerOf(context);
        // Three equal slots must each fit the widest four-character label.
        final filtersWidth =
            6 + 3 * (4 * text.scale(LingferTokens.fontSizeCaption + .5) + 14);
        final sortWidth =
            44 + 4 * text.scale(LingferTokens.fontSizeCaption - .5);
        if (bounds.maxWidth >=
            filtersWidth + sortWidth + LingferTokens.space8) {
          return Row(
            children: [
              Expanded(child: filters),
              const SizedBox(width: LingferTokens.space8),
              sortButton,
            ],
          );
        }
        return Column(
          children: [
            filters,
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    '共 $count 本',
                    style: TextStyle(
                      color: palette.inkSecondary,
                      fontSize: LingferTokens.fontSizeCaption,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(flex: 2, fit: FlexFit.loose, child: sortButton),
              ],
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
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
            child: _buildFilterAndSortRow(palette, visible.length),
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
          SliverLayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.crossAxisExtent;
              final scale = MediaQuery.textScalerOf(
                context,
              ).scale(LingferTokens.fontSizeCaption + .5);
              final tileMin = 96 + ((scale - 13.5) * 4).clamp(0, 54);
              const gap = LingferTokens.space16;
              final columns = ((width + gap) / (tileMin + gap)).floor().clamp(
                2,
                5,
              );
              final tileWidth = (width - (columns - 1) * gap) / columns;
              final titleHeight =
                  scale * 1.32 * 2 +
                  MediaQuery.textScalerOf(context).scale(12) * 1.32 +
                  6;
              return SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisSpacing: gap,
                  crossAxisSpacing: gap,
                  mainAxisExtent: tileWidth / .70 + titleHeight + 6,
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
              );
            },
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
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: Stack(
        children: [
          Semantics(
            button: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                HapticFeedback.lightImpact();
                onOpenBook();
              },
              onLongPress: () {
                HapticFeedback.mediumImpact();
                onManageBook();
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  ExcludeSemantics(
                    child: GeneratedBookCover(
                      title: book.title,
                      coverPath: book.coverPath,
                      sourceType: book.sourceType,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    book.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: LingferTokens.bodySerifFamily,
                      fontFamilyFallback: LingferTokens.displaySerifFallback,
                      color: palette.ink,
                      fontSize: LingferTokens.fontSizeCaption + .5,
                      height: 1.32,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -.1,
                    ),
                  ),
                  if (book.author.trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      book.author,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.inkSecondary,
                        fontSize: 12,
                        height: 1.32,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: AspectRatio(
              aspectRatio: .7,
              child: Align(
                alignment: Alignment.bottomRight,
                child: Semantics(
                  button: true,
                  label: '管理《${book.title}》',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onManageBook();
                    },
                    child: SizedBox.square(
                      dimension: 48,
                      child: Center(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: palette.surface.withValues(alpha: .94),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: palette.divider,
                              width: .6,
                            ),
                          ),
                          child: SizedBox.square(
                            dimension: 28,
                            child: Icon(
                              CupertinoIcons.ellipsis,
                              size: 15,
                              color: palette.ink,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
