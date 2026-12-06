import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/errors/app_error.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/booklist_repository.dart';

/// Displays the 12 curated public-domain English books grouped by exam tier (`T4.3`).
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
  final Map<String, String> _itemStatus = <String, String>{};

  Future<void> _selectItem(BooklistItem item) async {
    if (_loadingId != null) {
      return;
    }
    setState(() {
      _loadingId = item.id;
      _itemStatus.remove(item.id);
    });
    try {
      final bookId = await ref
          .read(booklistRepositoryProvider)
          .addCatalogBookToLibrary(item);
      if (mounted) {
        setState(() => _loadingId = null);
        widget.onBookOpened(bookId);
      }
    } on LingferError catch (err) {
      if (mounted) {
        setState(() {
          _loadingId = null;
          _itemStatus[item.id] = err.userMessage;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loadingId = null;
          _itemStatus[item.id] = '需要联网下载';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalogAsync = ref.watch(booklistCatalogProvider);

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
          return _BooklistRowCard(
            item: item,
            isLoading: _loadingId == item.id,
            statusMessage: _itemStatus[item.id],
            onTap: () => _selectItem(item),
          );
        },
      ),
    );
  }
}

class _BooklistRowCard extends StatelessWidget {
  const _BooklistRowCard({
    required this.item,
    required this.isLoading,
    required this.onTap,
    this.statusMessage,
  });

  final BooklistItem item;
  final bool isLoading;
  final String? statusMessage;
  final VoidCallback onTap;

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
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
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
                    ),
                    const SizedBox(width: LingferTokens.space8),
                    LingferLevelBadge(
                      label: item.tierLabel,
                      highlighted: item.isBundled,
                    ),
                  ],
                ),
                const SizedBox(height: LingferTokens.space4),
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
            const CupertinoActivityIndicator(),
          ],
        ],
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
      title: LingferStrings.browseBooklist,
      maxHeightFactor: 0.8,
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
