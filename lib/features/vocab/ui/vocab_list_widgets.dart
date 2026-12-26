import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/tables.dart';
import '../../../core/db/vocab_dao.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/vocab_service.dart';
import '../domain/vocab_profile_explainer.dart';
import 'vocab_detail_sheet.dart';
import 'vocab_profile_widgets.dart';

export 'vocab_profile_widgets.dart' show EmptyVocabPlaceholderCard;
export 'vocab_source_picker_sheet.dart' show VocabDueReviewHeaderCard;

/// A lazy sliver sharing the same viewport as the review and filter controls.
class GroupedVocabList extends StatelessWidget {
  const GroupedVocabList({
    required this.items,
    this.standaloneKnownProfiles = const <VocabProfile>[],
    super.key,
  });

  final List<VocabWithSource> items;
  final List<VocabProfile> standaloneKnownProfiles;

  static String _formatDate(DateTime dt) {
    final l = dt.toLocal();
    final m = l.month.toString().padLeft(2, '0');
    final d = l.day.toString().padLeft(2, '0');
    return '${l.year}-$m-$d';
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final size = MediaQuery.textScalerOf(context).scale(16);
    final totalCount = items.length + standaloneKnownProfiles.length;

    return SliverLayoutBuilder(
      builder: (context, bounds) {
        if (bounds.crossAxisExtent >= 640 && size <= 19) {
          return SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: LingferTokens.space12,
              crossAxisSpacing: LingferTokens.space16,
              mainAxisExtent: 100 + (size - 16).clamp(0, 3) * 3,
            ),
            itemCount: totalCount,
            itemBuilder: (context, index) => index < items.length
                ? VocabEntryTile(item: items[index])
                : KnownWordEntryTile(
                    profile: standaloneKnownProfiles[index - items.length],
                  ),
          );
        }

        return SliverList.builder(
          itemCount: totalCount,
          itemBuilder: (context, index) {
            if (index >= items.length) {
              final kp = standaloneKnownProfiles[index - items.length];
              final showKnownHeader = index == items.length;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (showKnownHeader)
                    Padding(
                      padding: const EdgeInsets.only(
                        top: LingferTokens.space12,
                        bottom: LingferTokens.space8,
                      ),
                      child: Row(
                        children: <Widget>[
                          Text(
                            '已标认识',
                            style: TextStyle(
                              color: palette.inkSecondary,
                              fontSize: LingferTokens.fontSizeCaption - 1,
                              fontWeight: FontWeight.w600,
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
                    padding: const EdgeInsets.only(
                      bottom: LingferTokens.space8,
                    ),
                    child: KnownWordEntryTile(profile: kp),
                  ),
                ],
              );
            }

            final item = items[index];
            final dateLabel = _formatDate(item.entry.createdAt);
            final prevDate = index > 0
                ? _formatDate(items[index - 1].entry.createdAt)
                : null;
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
      builder: (_) => VocabDetailSheet(item: item),
    );
  }

  Widget _buildtrailingSourceOrAction(
    BuildContext context,
    WidgetRef ref,
    LingferPalette palette,
  ) {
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
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
              color: palette.brand,
              fontSize: LingferTokens.fontSizeCaption - 1,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    }
    final isCompact =
        MediaQuery.sizeOf(context).width <
        LingferTokens.compactOuterWidthBreakpoint;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: isCompact ? 88 : 112),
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
          item.displaySourceTitle,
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
                  Row(
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          item.entry.lemma,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: LingferTokens.bodySerifFamily,
                            color: palette.ink,
                            fontSize: LingferTokens.fontSizeCardTitle + 0.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (item.contexts.length >= 2) ...<Widget>[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: palette.brand.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            LingferStrings.contextsCountBadge(
                              item.contexts.length,
                            ),
                            style: TextStyle(
                              color: palette.brand,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ] else if (item.isMastered) ...<Widget>[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: palette.background,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: palette.divider,
                              width: 0.65,
                            ),
                          ),
                          child: Text(
                            provenanceBadgeLabel(
                              item.profile?.stateSource ??
                                  VocabStateSource.unknown,
                              isKnownOrMastered: true,
                            ),
                            style: TextStyle(
                              color: palette.inkSecondary,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ],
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
            _buildtrailingSourceOrAction(context, ref, palette),
          ],
        ),
      ),
    );
  }
}
