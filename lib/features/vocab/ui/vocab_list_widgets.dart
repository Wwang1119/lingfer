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
import 'vocab_actions.dart';
import 'vocab_detail_sheet.dart';
import 'vocab_tile_summary.dart';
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
          Widget tile(int index) => index < items.length
              ? VocabEntryTile(item: items[index])
              : KnownWordEntryTile(
                  profile: standaloneKnownProfiles[index - items.length],
                );
          return SliverList.builder(
            itemCount: (totalCount + 1) ~/ 2,
            itemBuilder: (context, row) => Padding(
              padding: const EdgeInsets.only(bottom: LingferTokens.space12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: tile(row * 2)),
                  const SizedBox(width: LingferTokens.space16),
                  Expanded(
                    child: row * 2 + 1 < totalCount
                        ? tile(row * 2 + 1)
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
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

  Widget _sourceOrAction(
    BuildContext context,
    WidgetRef ref,
    LingferPalette palette,
  ) {
    if (item.isMastered) {
      return VocabTileAction(
        label: LingferStrings.relearnAction,
        onPressed: () => ref.read(vocabServiceProvider).toggleSavedCard(item),
      );
    }
    final scale = MediaQuery.textScalerOf(context).scale(12);
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: scale > 14 ? 226 : 112),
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
            fontFamilyFallback: LingferTokens.displaySerifFallback,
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
    final provenance = item.contexts.length >= 2
        ? LingferStrings.contextsCountBadge(item.contexts.length)
        : item.isMastered
        ? provenanceBadgeLabel(
            item.profile?.stateSource ?? VocabStateSource.unknown,
            isKnownOrMastered: true,
          )
        : null;

    return Dismissible(
      key: ValueKey<String>(item.entry.id),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) async {
        await confirmRemoveSavedCard(context, ref, item);
        // The database stream owns removal. A failed write or a concurrent
        // change leaves the original card visible and swipeable.
        return false;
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
        child: VocabTileSummary(
          lemma: item.entry.lemma,
          sense: briefSense,
          known: item.isMastered,
          provenance: provenance,
          trailing: _sourceOrAction(context, ref, palette),
        ),
      ),
    );
  }
}
