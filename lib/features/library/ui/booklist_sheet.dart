import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/app_database.dart';
import '../../../core/errors/app_error.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/booklist_repository.dart';
import '../data/books_stream.dart';
import 'catalog_card.dart';
import 'catalog_filters.dart';
import 'shelf_status_view.dart';
import 'catalog_preview.dart';

/// A local catalogue, with the same discovery flow for new and existing readers.
class BooklistCatalogView extends ConsumerStatefulWidget {
  const BooklistCatalogView({
    required this.onBookOpened,
    this.headerWidget,
    this.notices,
    super.key,
  });

  final ValueChanged<String> onBookOpened;
  final Widget? headerWidget;
  final Widget? notices;

  @override
  ConsumerState<BooklistCatalogView> createState() =>
      _BooklistCatalogViewState();
}

class _BooklistCatalogViewState extends ConsumerState<BooklistCatalogView> {
  final _search = TextEditingController();
  var _filters = const CatalogFilters();
  var _quick = 0;
  BooklistItem? _preview;
  String? _loadingId;
  BooklistDownloadCancelToken? _cancelToken;
  final Map<String, String> _itemStatus = <String, String>{};

  @override
  void dispose() {
    _cancelToken?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _cancelActiveDownload() {
    _cancelToken?.cancel();
    setState(() {
      _cancelToken = null;
      _loadingId = null;
    });
  }

  void _back() {
    _cancelActiveDownload();
    setState(() => _preview = null);
  }

  void _reset() {
    _search.clear();
    setState(() {
      _filters = const CatalogFilters();
      _quick = 0;
    });
  }

  void _inspect(BooklistItem item, Book? existing) {
    if (_loadingId != null) return;
    FocusScope.of(context).unfocus();
    if (item.preview.isEmpty) {
      _selectItem(item, existing);
    } else {
      setState(() => _preview = item);
    }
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
        _itemStatus[item.id] = LingferCatalogStrings.addFailed;
      });
    }
  }

  Widget _results(List<BooklistItem> items, List<Book> shelf, double bottom) {
    final palette = LingferAppTheme.paletteOf(context);
    final results = items
        .where(
          (b) =>
              b.matches(_search.text) &&
              _filters.accepts(b) &&
              (_quick == 0 ||
                  (_quick == 1 ? b.chapterCount == 1 : b.chapterCount > 1)),
        )
        .toList();
    return ListView(
      key: const PageStorageKey('booklist-results'),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.only(bottom: bottom),
      children: [
        ?widget.notices,
        if (widget.headerWidget != null) ...[
          widget.headerWidget!,
          const SizedBox(height: 12),
        ],
        if (items.isNotEmpty)
          CatalogControls(
            items: items,
            search: _search,
            filters: _filters,
            quick: _quick,
            onSearch: () => setState(() {}),
            onQuick: (value) => setState(() => _quick = value),
            onFilters: (value) => setState(() => _filters = value),
          ),
        if (results.isEmpty) ...[
          const SizedBox(height: 24),
          Text(
            items.isEmpty
                ? LingferCatalogStrings.empty
                : LingferCatalogStrings.noMatch,
            textAlign: TextAlign.center,
            style: TextStyle(color: palette.inkSecondary),
          ),
          if (items.isNotEmpty)
            CupertinoButton(
              onPressed: _reset,
              child: const Text(LingferCatalogStrings.clear),
            ),
        ],
        for (final book in results) ...[
          CatalogCard(
            item: book,
            onTap: () => _inspect(book, book.existing(shelf)),
            existing: book.existing(shelf) != null,
            canUpgrade: book.hasPreviousSample(shelf),
            status: _itemStatus[book.id],
            onCancel: _loadingId == book.id ? _cancelActiveDownload : null,
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final copies = ref.watch(booksStreamProvider);
    if (copies.hasError || !copies.hasValue) {
      return ShelfStatusView(
        notices: widget.notices,
        loading: !copies.hasError,
      );
    }
    final shelf = copies.requireValue;
    final item = _preview;
    final bottom = widget.headerWidget == null
        ? 12.0
        : LingferTokens.floatingNavClearance(context);
    if (item != null) {
      final existing = item.existing(shelf);
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (popped, result) {
          if (!popped && mounted) _back();
        },
        child: CatalogPreview(
          notices: widget.notices,
          item: item,
          existing: existing != null,
          hasSample: item.hasPreviousSample(shelf),
          bottom: bottom,
          loading: _loadingId == item.id,
          status: _itemStatus[item.id],
          onBack: _back,
          onCancel: _cancelActiveDownload,
          onConfirm: () => _selectItem(item, existing),
        ),
      );
    }
    return ref
        .watch(booklistCatalogProvider)
        .when(
          loading: () =>
              ShelfStatusView(notices: widget.notices, loading: true),
          error: (_, _) => ListView(
            padding: EdgeInsets.only(bottom: bottom),
            children: [
              ?widget.notices,
              Text(
                LingferCatalogStrings.listingFailed,
                style: TextStyle(color: palette.inkSecondary),
              ),
              CupertinoButton(
                onPressed: () => ref.invalidate(booklistCatalogProvider),
                child: const Text(LingferCatalogStrings.reload),
              ),
            ],
          ),
          data: (items) {
            return _results(items, shelf, bottom);
          },
        );
  }
}

class BooklistBottomSheet extends StatelessWidget {
  const BooklistBottomSheet({required this.onBookOpened, super.key});

  final ValueChanged<String> onBookOpened;

  @override
  Widget build(BuildContext context) {
    return LingferBottomSheetShell(
      title:
          MediaQuery.sizeOf(context).height -
                  MediaQuery.viewInsetsOf(context).bottom <
              420
          ? null
          : LingferStrings.p1CuratedBooks,
      maxHeightFactor: 0.90,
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
  const EmptyShelfBooklistView({
    required this.onBookOpened,
    this.notices,
    super.key,
  });
  final Widget? notices;

  final ValueChanged<String> onBookOpened;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return BooklistCatalogView(
      onBookOpened: onBookOpened,
      notices: notices,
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
