import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/providers.dart';
import '../../../core/errors/app_error.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/booklist_repository.dart';
import 'bookshelf_sheets.dart';

final _catalogShelfBooksProvider = StreamProvider<List<Book>>(
  (ref) => ref.watch(booksDaoProvider).watchAllBooks(),
);

/// Displays the 12 curated public-domain English books with explicit
/// `本地可用` vs `需下载` vs `已在书架` badges (`T4.3` & `P1`).
class BooklistCatalogView extends ConsumerStatefulWidget {
  const BooklistCatalogView({
    required this.onBookOpened,
    this.headerWidget,
    super.key,
  });

  final ValueChanged<String> onBookOpened;
  final Widget? headerWidget;

  @override
  ConsumerState<BooklistCatalogView> createState() =>
      _BooklistCatalogViewState();
}

class _BooklistCatalogViewState extends ConsumerState<BooklistCatalogView> {
  String? _loadingId;
  BooklistDownloadCancelToken? _cancelToken;
  final Map<String, String> _itemStatus = <String, String>{};

  @override
  void dispose() {
    _cancelToken?.cancel();
    super.dispose();
  }

  void _cancelActiveDownload() {
    _cancelToken?.cancel();
    setState(() {
      _cancelToken = null;
      _loadingId = null;
    });
  }

  Book? _findExistingOnShelf(BooklistItem item, List<Book> shelfBooks) {
    final target = item.title.trim().toLowerCase();
    for (final book in shelfBooks) {
      if (book.title.trim().toLowerCase() == target &&
          isCuratedCatalogBook(book)) {
        return book;
      }
    }
    return null;
  }

  Future<void> _selectItem(BooklistItem item, Book? existingBook) async {
    if (_loadingId != null) return;
    HapticFeedback.selectionClick();
    if (existingBook != null) {
      widget.onBookOpened(existingBook.id);
      return;
    }

    final token = BooklistDownloadCancelToken();
    setState(() {
      _loadingId = item.id;
      _cancelToken = token;
      _itemStatus.remove(item.id);
    });
    try {
      final bookId = await ref
          .read(booklistRepositoryProvider)
          .addCatalogBookCancelable(item, cancelToken: token);
      if (!mounted || token.isCancelled) return;
      setState(() {
        _loadingId = null;
        _cancelToken = null;
      });
      if (bookId != null) {
        widget.onBookOpened(bookId);
      }
    } on LingferError catch (err) {
      if (!mounted || token.isCancelled) return;
      setState(() {
        _loadingId = null;
        _cancelToken = null;
        _itemStatus[item.id] = err.userMessage;
      });
    } catch (_) {
      if (!mounted || token.isCancelled) return;
      setState(() {
        _loadingId = null;
        _cancelToken = null;
        _itemStatus[item.id] = '需要联网下载';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalogAsync = ref.watch(booklistCatalogProvider);
    final shelfBooks =
        ref.watch(_catalogShelfBooksProvider).asData?.value ?? const <Book>[];

    return catalogAsync.when(
      loading: () => const Center(child: CupertinoActivityIndicator()),
      error: (_, _) => const SizedBox.shrink(),
      data: (items) => ListView.separated(
        padding: EdgeInsets.only(
          bottom: widget.headerWidget != null
              ? LingferTokens.floatingNavClearance(context)
              : LingferTokens.space16,
        ),
        itemCount: items.length + (widget.headerWidget != null ? 1 : 0),
        separatorBuilder: (_, _) =>
            const SizedBox(height: LingferTokens.space12),
        itemBuilder: (context, index) {
          if (widget.headerWidget != null) {
            if (index == 0) {
              return widget.headerWidget!;
            }
            index -= 1;
          }
          final item = items[index];
          final existing = _findExistingOnShelf(item, shelfBooks);
          return _BooklistRowCard(
            item: item,
            isAlreadyOnShelf: existing != null,
            isLoading: _loadingId == item.id,
            statusMessage: _itemStatus[item.id],
            onTap: () => _selectItem(item, existing),
            onCancel: _loadingId == item.id ? _cancelActiveDownload : null,
          );
        },
      ),
    );
  }
}

class _BooklistRowCard extends StatelessWidget {
  const _BooklistRowCard({
    required this.item,
    required this.isAlreadyOnShelf,
    required this.isLoading,
    required this.onTap,
    this.onCancel,
    this.statusMessage,
  });

  final BooklistItem item;
  final bool isAlreadyOnShelf;
  final bool isLoading;
  final String? statusMessage;
  final VoidCallback onTap;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return LingferSurfaceCard(
      onTap: onTap,
      padding: const EdgeInsets.all(LingferTokens.space12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 56,
            child: GeneratedBookCover(title: item.title, author: item.author),
          ),
          const SizedBox(width: LingferTokens.space12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: LingferTokens.bodySerifFamily,
                    color: palette.ink,
                    fontSize: LingferTokens.fontSizeCardTitle,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  item.author,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: LingferTokens.bodySerifFamily,
                    color: palette.inkSecondary,
                    fontSize: LingferTokens.fontSizeCaption - 1,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    LingferLevelBadge(
                      label: item.tierLabel,
                      highlighted: item.isBundled,
                    ),
                    _AvailabilityTag(
                      itemId: item.id,
                      isAlreadyOnShelf: isAlreadyOnShelf,
                      isBundled: item.isBundled,
                      palette: palette,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  item.summaryZh,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: palette.inkSecondary,
                    fontSize: LingferTokens.fontSizeCaption,
                  ),
                ),
                if (statusMessage != null) ...<Widget>[
                  const SizedBox(height: LingferTokens.space4),
                  Text(
                    statusMessage!,
                    style: TextStyle(
                      color: palette.danger,
                      fontSize: LingferTokens.fontSizeCaption,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (isLoading) ...<Widget>[
            const SizedBox(width: LingferTokens.space8),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const CupertinoActivityIndicator(),
                if (onCancel != null)
                  CupertinoButton(
                    key: ValueKey<String>('booklist_cancel_${item.id}'),
                    padding: const EdgeInsets.only(top: 6),
                    minimumSize: const Size(36, 24),
                    onPressed: onCancel,
                    child: Text(
                      LingferStrings.cancel,
                      style: TextStyle(
                        color: palette.inkSecondary,
                        fontSize: LingferTokens.fontSizeCaption - 2,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _AvailabilityTag extends StatelessWidget {
  const _AvailabilityTag({
    required this.itemId,
    required this.isAlreadyOnShelf,
    required this.isBundled,
    required this.palette,
  });

  final String itemId;
  final bool isAlreadyOnShelf;
  final bool isBundled;
  final LingferPalette palette;

  @override
  Widget build(BuildContext context) {
    final String label;
    final Color bg;
    final Color fg;
    final String suffix;

    if (isAlreadyOnShelf) {
      label = LingferStrings.booklistAlreadyOnShelf;
      bg = LingferTokens.successTint;
      fg = palette.success;
      suffix = 'on_shelf';
    } else if (isBundled) {
      label = LingferStrings.booklistLocalReady;
      bg = LingferTokens.successTint;
      fg = palette.success;
      suffix = 'local';
    } else {
      label = LingferStrings.booklistNeedsDownload;
      bg = palette.background;
      fg = palette.inkSecondary;
      suffix = 'remote';
    }

    return Container(
      key: ValueKey<String>('booklist_avail_${itemId}_$suffix'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: !isAlreadyOnShelf && !isBundled
            ? Border.all(color: palette.divider)
            : null,
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fg,
          fontSize: LingferTokens.fontSizeCaption - 2,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class BooklistBottomSheet extends StatelessWidget {
  const BooklistBottomSheet({required this.onBookOpened, super.key});

  final ValueChanged<String> onBookOpened;

  @override
  Widget build(BuildContext context) {
    return LingferBottomSheetShell(
      title: LingferStrings.p1CuratedBooks,
      maxHeightFactor: 0.82,
      child: BooklistCatalogView(
        onBookOpened: (bookId) {
          Navigator.of(context).pop();
          onBookOpened(bookId);
        },
      ),
    );
  }
}

class EmptyShelfBooklistView extends StatelessWidget {
  const EmptyShelfBooklistView({required this.onBookOpened, super.key});

  final ValueChanged<String> onBookOpened;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return BooklistCatalogView(
      onBookOpened: onBookOpened,
      headerWidget: Padding(
        padding: const EdgeInsets.only(bottom: LingferTokens.space4),
        child: LingferSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                LingferStrings.emptyLibraryTitle,
                style: TextStyle(
                  color: palette.ink,
                  fontSize: LingferTokens.fontSizeCardTitle,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: LingferTokens.space4),
              Text(
                LingferStrings.emptyLibrarySubtitle,
                style: TextStyle(
                  color: palette.inkSecondary,
                  fontSize: LingferTokens.fontSizeCaption,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
