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
import 'catalog_filters.dart';
import 'catalog_preview.dart';

final _catalogShelfBooksProvider = StreamProvider<List<Book>>(
  (ref) => ref.watch(booksDaoProvider).watchAllBooks(),
);

/// A local catalogue, with the same discovery flow for new and existing readers.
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
        _itemStatus[item.id] = '加入书架失败，请检查存储空间后重试。';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final shelf =
        ref.watch(_catalogShelfBooksProvider).asData?.value ?? const <Book>[];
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
          loading: () => const Center(child: CupertinoActivityIndicator()),
          error: (_, _) => ListView(
            shrinkWrap: true,
            children: [
              Text(
                '暂时无法读取书目，你仍然可以导入本地文件。',
                style: TextStyle(color: palette.inkSecondary),
              ),
              CupertinoButton(
                onPressed: () => ref.invalidate(booklistCatalogProvider),
                child: const Text('重新加载'),
              ),
            ],
          ),
          data: (items) {
            final results = items
                .where(
                  (b) =>
                      b.matches(_search.text) &&
                      _filters.accepts(b) &&
                      (_quick == 0 ||
                          (_quick == 1
                              ? b.chapterCount == 1
                              : b.chapterCount > 1)),
                )
                .toList();
            return ListView(
              key: const PageStorageKey('booklist-results'),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.only(bottom: bottom),
              children: [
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
                    items.isEmpty ? '暂无精选原著' : '没有找到匹配的书',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: palette.inkSecondary),
                  ),
                  if (items.isNotEmpty)
                    CupertinoButton(
                      onPressed: _reset,
                      child: const Text('清空搜索和筛选'),
                    ),
                ],
                for (final book in results) ...[
                  _CatalogCard(
                    item: book,
                    onTap: () => _inspect(book, book.existing(shelf)),
                    existing: book.existing(shelf) != null,
                    canUpgrade: book.hasPreviousSample(shelf),
                    status: _itemStatus[book.id],
                    onCancel: _loadingId == book.id
                        ? _cancelActiveDownload
                        : null,
                  ),
                  const SizedBox(height: 12),
                ],
              ],
            );
          },
        );
  }
}

class _CatalogCard extends StatelessWidget {
  const _CatalogCard({
    required this.item,
    required this.onTap,
    required this.existing,
    required this.canUpgrade,
    required this.status,
    required this.onCancel,
  });
  final BooklistItem item;
  final bool existing, canUpgrade;
  final String? status;
  final VoidCallback onTap;
  final VoidCallback? onCancel;
  @override
  Widget build(BuildContext context) {
    final p = LingferAppTheme.paletteOf(context);
    final meta = TextStyle(fontSize: 13, color: p.inkSecondary, height: 1.45);
    return Semantics(
      button: true,
      hint: item.preview.isNotEmpty ? '查看开头并试读' : null,
      child: LingferSurfaceCard(
        key: ValueKey('catalog_${item.id}'),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 56,
                  child: GeneratedBookCover(
                    title: item.title,
                    author: item.author,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (item.titleZh.isNotEmpty)
                        Text(
                          item.titleZh,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: p.ink,
                          ),
                        ),
                      Text(
                        item.title,
                        style: TextStyle(
                          fontSize: item.titleZh.isEmpty ? 17 : 15,
                          height: 1.5,
                          color: p.ink,
                          fontFamily: LingferTokens.bodySerifFamily,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        [
                          item.author,
                          if (item.genre.isNotEmpty) item.genre,
                        ].join(' · '),
                        style: meta,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _AvailabilityTag(
                  itemId: item.id,
                  isAlreadyOnShelf: existing,
                  isBundled: item.isBundled,
                  palette: p,
                ),
                if (item.scope.isNotEmpty) Text(item.scope, style: meta),
                Text(item.language, style: meta),
              ],
            ),
            if (item.wordCount > 0) ...[
              const SizedBox(height: 4),
              Text('${item.wordLabel}  ·  ${item.tierLabel}参考', style: meta),
            ],
            const SizedBox(height: 6),
            Text(
              item.summaryZh,
              style: TextStyle(fontSize: 14, height: 1.5, color: p.ink),
            ),
            if (canUpgrade && !existing)
              Text(
                '已收藏旧版选读，可另存完整版',
                style: TextStyle(color: p.brand, fontSize: 14),
              ),
            if (item.preview.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Flexible(
                      child: Text(
                        '试读开头',
                        style: TextStyle(
                          color: p.brand,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Icon(
                      CupertinoIcons.chevron_forward,
                      size: 14,
                      color: p.brand,
                    ),
                  ],
                ),
              ),
            if (status != null)
              Text(status!, style: TextStyle(color: p.danger)),
            if (onCancel != null)
              CupertinoButton(
                onPressed: onCancel,
                key: ValueKey('booklist_cancel_${item.id}'),
                child: const Text('取消'),
              ),
          ],
        ),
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
      bg = palette.success.withValues(alpha: 0.12);
      fg = palette.success;
      suffix = 'on_shelf';
    } else if (isBundled) {
      label = LingferStrings.booklistLocalReady;
      bg = palette.success.withValues(alpha: 0.12);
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
          fontSize: LingferTokens.fontSizeCaption,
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
