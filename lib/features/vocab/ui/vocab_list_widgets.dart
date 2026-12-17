import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/vocab_dao.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/vocab_service.dart';
import 'vocab_detail_sheet.dart';

class VocabDueReviewHeaderCard extends StatelessWidget {
  const VocabDueReviewHeaderCard({
    required this.dueCount,
    this.onStartReview,
    super.key,
  });

  final int dueCount;
  final VoidCallback? onStartReview;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final isDark = palette.brightness == Brightness.dark;
    final hasDue = dueCount > 0;
    final iconBg =
        hasDue ? LingferTokens.amberTint : LingferTokens.successTint;
    final iconColor = hasDue ? palette.revisit : palette.success;

    return LingferSurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: <Widget>[
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: isDark ? iconBg.withValues(alpha: 0.25) : iconBg,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              hasDue ? CupertinoIcons.sparkles : CupertinoIcons.checkmark_seal,
              size: 19,
              color: iconColor,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  LingferStrings.dueReviewHeader(dueCount),
                  style: TextStyle(
                    color: palette.ink,
                    fontSize: LingferTokens.fontSizeBody - 0.5,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
                if (!hasDue) ...<Widget>[
                  const SizedBox(height: 2.5),
                  Text(
                    LingferStrings.noReviewDueSubtitle,
                    style: TextStyle(
                      color: palette.inkSecondary,
                      fontSize: LingferTokens.fontSizeCaption - 0.5,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (hasDue) ...<Widget>[
            const SizedBox(width: LingferTokens.space12),
            LingferPrimaryButton(
              label: LingferStrings.startReview,
              expand: false,
              onPressed: onStartReview,
            ),
          ],
        ],
      ),
    );
  }
}

class EmptyVocabPlaceholderCard extends StatelessWidget {
  const EmptyVocabPlaceholderCard({
    required this.isMasteredTab,
    super.key,
  });

  final bool isMasteredTab;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final isDark = palette.brightness == Brightness.dark;
    final badgeTint =
        isDark ? LingferTokens.brandTintDark : LingferTokens.brandTintLight;

    final titleText = isMasteredTab
        ? LingferStrings.noMasteredVocabTitle
        : LingferStrings.noVocabTitle;

    return Center(
      child: LingferSurfaceCard(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: badgeTint,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(
                isMasteredTab
                    ? CupertinoIcons.checkmark_seal
                    : CupertinoIcons.bookmark,
                color: palette.brand,
                size: 24,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              titleText,
              style: TextStyle(
                fontFamily: LingferTokens.editorialHeadingFontFor(titleText),
                fontFamilyFallback: LingferTokens.displaySerifFallback,
                color: palette.ink,
                fontSize: LingferTokens.fontSizeCardTitle,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: LingferTokens.space8),
            Text(
              isMasteredTab
                  ? LingferStrings.noMasteredVocabSubtitle
                  : LingferStrings.noVocabSubtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: palette.inkSecondary,
                fontSize: LingferTokens.fontSizeCaption,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class GroupedVocabList extends ConsumerWidget {
  const GroupedVocabList({required this.items, super.key});

  final List<VocabWithSource> items;

  static String _formatDate(DateTime dt) {
    final l = dt.toLocal();
    final m = l.month.toString().padLeft(2, '0');
    final d = l.day.toString().padLeft(2, '0');
    return '${l.year}-$m-$d';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = LingferAppTheme.paletteOf(context);
    final bottomPad = LingferTokens.floatingNavClearance(context);
    final isWide = MediaQuery.sizeOf(context).width >= 600;

    if (isWide) {
      return GridView.builder(
        primary: true,
        padding: EdgeInsets.only(bottom: bottomPad),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: LingferTokens.space12,
          crossAxisSpacing: LingferTokens.space16,
          mainAxisExtent: 88,
        ),
        itemCount: items.length,
        itemBuilder: (context, index) => VocabEntryTile(item: items[index]),
      );
    }

    return ListView.builder(
      primary: true,
      padding: EdgeInsets.only(bottom: bottomPad),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        final dateLabel = _formatDate(item.entry.createdAt);
        final prevDate =
            index > 0 ? _formatDate(items[index - 1].entry.createdAt) : null;
        final showHeader = dateLabel != prevDate;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (showHeader)
              Padding(
                padding: const EdgeInsets.only(
                  top: LingferTokens.space12,
                  bottom: LingferTokens.space8,
                ),
                child: Row(
                  children: <Widget>[
                    Text(
                      dateLabel,
                      style: TextStyle(
                        color: palette.inkSecondary,
                        fontSize: LingferTokens.fontSizeCaption - 1,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.4,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Container(
                        height: 0.75,
                        color: palette.divider.withValues(alpha: 0.75),
                      ),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(bottom: LingferTokens.space8),
              child: VocabEntryTile(item: item),
            ),
          ],
        );
      },
    );
  }
}

class VocabEntryTile extends ConsumerWidget {
  const VocabEntryTile({required this.item, super.key});

  final VocabWithSource item;

  void _openDetail(BuildContext context) {
    HapticFeedback.lightImpact();
    LingferBottomSheetShell.show<void>(
      context: context,
      builder: (_) => VocabDetailSheet(
        item: item,
        onJumpToSource: item.bookExists
            ? () => context.push(LingferRoutes.readerPath(
                  item.entry.bookId,
                  paragraphId: item.entry.paragraphId,
                ))
            : null,
      ),
    );
  }

  Widget _buildTrailingBadge(WidgetRef ref, LingferPalette palette) {
    if (item.isMastered) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          ref.read(vocabServiceProvider).relearnVocabEntry(item.entry);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: LingferTokens.segmentedTrackColor(palette),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: palette.divider, width: 0.75),
          ),
          child: Text(
            LingferStrings.relearnAction,
            style: TextStyle(
              color: palette.brand,
              fontSize: LingferTokens.fontSizeCaption - 1,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 112),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
        decoration: BoxDecoration(
          color: palette.background,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: palette.divider.withValues(alpha: 0.75),
            width: 0.65,
          ),
        ),
        child: Text(
          item.bookTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: LingferTokens.bodySerifFamily,
            color: palette.inkSecondary,
            fontSize: 11.5,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = LingferAppTheme.paletteOf(context);
    final briefSense = item.entry.contextSense.trim().isNotEmpty
        ? item.entry.contextSense
        : item.entry.dictSense.split('\n').first;
    final accentColor = item.isMastered ? palette.success : palette.revisit;

    return Dismissible(
      key: ValueKey<String>(item.entry.id),
      direction: DismissDirection.endToStart,
      onDismissed: (_) {
        HapticFeedback.mediumImpact();
        ref.read(vocabServiceProvider).deleteVocab(item.entry.id);
      },
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: LingferTokens.space16),
        decoration: BoxDecoration(
          color: palette.danger,
          borderRadius: BorderRadius.circular(LingferTokens.cardRadius),
        ),
        child: Icon(CupertinoIcons.delete, color: palette.onBrand),
      ),
      child: LingferSurfaceCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        onTap: () => _openDetail(context),
        child: Row(
          children: <Widget>[
            Container(
              width: 3,
              height: 36,
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.75),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    item.entry.lemma,
                    style: TextStyle(
                      fontFamily: LingferTokens.bodySerifFamily,
                      color: palette.ink,
                      fontSize: LingferTokens.fontSizeCardTitle + 0.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    briefSense,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: palette.inkSecondary,
                      fontSize: LingferTokens.fontSizeCaption,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: LingferTokens.space8),
            _buildTrailingBadge(ref, palette),
          ],
        ),
      ),
    );
  }
}
