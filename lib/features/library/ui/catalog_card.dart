import 'package:flutter/cupertino.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/booklist_repository.dart';

class CatalogCard extends StatelessWidget {
  const CatalogCard({
    required this.item,
    required this.onTap,
    required this.existing,
    required this.canUpgrade,
    required this.status,
    required this.onCancel,
    super.key,
  });
  final BooklistItem item;
  final bool existing, canUpgrade;
  final String? status;
  final VoidCallback onTap;
  final VoidCallback? onCancel;
  Widget _heading(BuildContext context, TextStyle meta) {
    final p = LingferAppTheme.paletteOf(context);
    final title = Column(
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
          [item.author, if (item.genre.isNotEmpty) item.genre].join(' · '),
          style: meta,
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, box) {
        // A decorative cover must not squeeze the title into a column of letters.
        if (box.maxWidth < MediaQuery.textScalerOf(context).scale(15) * 11) {
          return title;
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 56,
              child: ExcludeSemantics(
                child: GeneratedBookCover(
                  title: item.title,
                  author: item.author,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(child: title),
          ],
        );
      },
    );
  }

  Widget _sampleLink(LingferPalette p) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Flexible(
          child: Text(
            LingferCatalogStrings.sample,
            style: TextStyle(
              color: p.brand,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Icon(CupertinoIcons.chevron_forward, size: 14, color: p.brand),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = LingferAppTheme.paletteOf(context);
    final meta = TextStyle(fontSize: 13, color: p.inkSecondary, height: 1.45);
    return Semantics(
      button: true,
      hint: item.preview.isNotEmpty ? LingferCatalogStrings.sampleHint : null,
      child: LingferSurfaceCard(
        key: ValueKey('catalog_${item.id}'),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _heading(context, meta),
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
              Text(
                LingferCatalogStrings.tier(item.wordLabel, item.tierLabel),
                style: meta,
              ),
            ],
            const SizedBox(height: 6),
            Text(
              item.summaryZh,
              style: TextStyle(fontSize: 14, height: 1.5, color: p.ink),
            ),
            if (canUpgrade && !existing)
              Text(
                LingferCatalogStrings.oldEdition,
                style: TextStyle(color: p.brand, fontSize: 14),
              ),
            if (item.preview.isNotEmpty) _sampleLink(p),
            if (status != null)
              Text(status!, style: TextStyle(color: p.danger)),
            if (onCancel != null)
              CupertinoButton(
                onPressed: onCancel,
                key: ValueKey('booklist_cancel_${item.id}'),
                child: const Text(LingferStrings.cancel),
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
