import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/app_database.dart';
import '../../../shared/widgets/widgets.dart';

class ShelfGrid extends StatelessWidget {
  const ShelfGrid({
    required this.visible,
    required this.onOpenBook,
    required this.onManageBook,
    super.key,
  });
  final List<Book> visible;
  final ValueChanged<Book> onOpenBook, onManageBook;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.crossAxisExtent;
        final scale = MediaQuery.textScalerOf(
          context,
        ).scale(LingferTokens.fontSizeCaption + .5);
        final tileMin = 96 + ((scale - 13.5) * 4).clamp(0, 54);
        const gap = LingferTokens.space16;
        final columns = ((width + gap) / (tileMin + gap)).floor().clamp(2, 5);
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

  Widget _manageButton() => Positioned(
    left: 0,
    right: 0,
    top: 0,
    child: AspectRatio(
      aspectRatio: .7,
      child: Align(
        alignment: Alignment.bottomRight,
        child: Semantics(
          button: true,
          label: LingferShelfStrings.manage(book.title),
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
                    border: Border.all(color: palette.divider, width: .6),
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
  );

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
          _manageButton(),
        ],
      ),
    );
  }
}
