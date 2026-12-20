import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/vocab_dao.dart';
import '../../../shared/widgets/widgets.dart';

class VocabDueReviewHeaderCard extends StatelessWidget {
  const VocabDueReviewHeaderCard({
    required this.dueCount,
    this.onStartReview,
    this.onReviewBySource,
    super.key,
  });

  final int dueCount;
  final VoidCallback? onStartReview;
  final VoidCallback? onReviewBySource;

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
          if (onReviewBySource != null) ...<Widget>[
            const SizedBox(width: LingferTokens.space8),
            GestureDetector(
              key: const Key('vocab_review_by_source_button'),
              behavior: HitTestBehavior.opaque,
              onTap: () {
                HapticFeedback.selectionClick();
                onReviewBySource!();
              },
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                decoration: BoxDecoration(
                  color: palette.background,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: palette.divider),
                ),
                child: Text(
                  LingferStrings.reviewBySourceAction,
                  style: TextStyle(
                    color: palette.brand,
                    fontSize: LingferTokens.fontSizeCaption,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
          if (hasDue) ...<Widget>[
            const SizedBox(width: LingferTokens.space8),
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

class VocabSourceBucket {
  const VocabSourceBucket({
    required this.sourceKey,
    required this.title,
    required this.learningCount,
    required this.dueCount,
    required this.totalCount,
  });

  final String sourceKey;
  final String title;
  final int learningCount;
  final int dueCount;
  final int totalCount;
}

List<VocabSourceBucket> buildVocabSourceBuckets(
  List<VocabWithSource> items, {
  DateTime? asOf,
}) {
  final cutoff = asOf ?? DateTime.now();
  final map = <String, ({String title, int learning, int due, int total})>{};

  for (final item in items) {
    final isLearning = !item.isMastered;
    final isDue = isLearning &&
        (item.reviewState == null || !item.reviewState!.dueAt.isAfter(cutoff));

    final seenKeysForWord = <String>{};
    if (item.contexts.isNotEmpty) {
      for (final ctx in item.contexts) {
        final key = item.sourceKeyForContext(ctx);
        if (key.isEmpty || !seenKeysForWord.add(key)) continue;
        final title = item.titleForContext(ctx);
        final prev = map[key];
        map[key] = (
          title: prev?.title ?? title,
          learning: (prev?.learning ?? 0) + (isLearning ? 1 : 0),
          due: (prev?.due ?? 0) + (isDue ? 1 : 0),
          total: (prev?.total ?? 0) + 1,
        );
      }
    } else if (item.entry.bookId.trim().isNotEmpty) {
      final key = item.entry.bookId.trim();
      final prev = map[key];
      map[key] = (
        title: prev?.title ?? item.displaySourceTitle,
        learning: (prev?.learning ?? 0) + (isLearning ? 1 : 0),
        due: (prev?.due ?? 0) + (isDue ? 1 : 0),
        total: (prev?.total ?? 0) + 1,
      );
    }
  }

  final buckets = map.entries
      .map(
        (e) => VocabSourceBucket(
          sourceKey: e.key,
          title: e.value.title,
          learningCount: e.value.learning,
          dueCount: e.value.due,
          totalCount: e.value.total,
        ),
      )
      .toList();
  buckets.sort((a, b) {
    final dueCmp = b.dueCount.compareTo(a.dueCount);
    if (dueCmp != 0) return dueCmp;
    return b.learningCount.compareTo(a.learningCount);
  });
  return buckets;
}

/// Horizontal source filter strip in [VocabScreen] (`全部来源` + papers/books).
class VocabSourceFilterStrip extends StatelessWidget {
  const VocabSourceFilterStrip({
    required this.buckets,
    required this.selectedSourceKey,
    required this.onSelectSource,
    super.key,
  });

  final List<VocabSourceBucket> buckets;
  final String? selectedSourceKey;
  final ValueChanged<String?> onSelectSource;

  @override
  Widget build(BuildContext context) {
    if (buckets.isEmpty) return const SizedBox.shrink();
    final palette = LingferAppTheme.paletteOf(context);

    Widget buildChip({
      required Key chipKey,
      required String label,
      required bool active,
      required VoidCallback onTap,
    }) {
      return GestureDetector(
        key: chipKey,
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: active
                ? palette.brand.withValues(alpha: 0.12)
                : palette.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: active
                  ? palette.brand.withValues(alpha: 0.45)
                  : palette.divider,
            ),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: active ? palette.brand : palette.inkSecondary,
              fontSize: LingferTokens.fontSizeCaption - 1,
              fontWeight: active ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: 32,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: <Widget>[
          buildChip(
            chipKey: const Key('vocab_source_chip_all'),
            label: LingferStrings.reviewAllSourcesFilter,
            active: selectedSourceKey == null,
            onTap: () => onSelectSource(null),
          ),
          for (final b in buckets) ...<Widget>[
            const SizedBox(width: LingferTokens.space8),
            buildChip(
              chipKey: ValueKey<String>('vocab_source_chip_${b.sourceKey}'),
              label: '${b.title} · ${b.totalCount}',
              active: selectedSourceKey == b.sourceKey,
              onTap: () => onSelectSource(
                selectedSourceKey == b.sourceKey ? null : b.sourceKey,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Bottom sheet presenting the `按来源` review entry (`L1.3`).
class VocabSourcePickerSheet extends StatelessWidget {
  const VocabSourcePickerSheet({
    required this.buckets,
    required this.onSelectBucket,
    super.key,
  });

  final List<VocabSourceBucket> buckets;
  final ValueChanged<VocabSourceBucket> onSelectBucket;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final reviewable =
        buckets.where((b) => b.learningCount > 0).toList(growable: false);

    return LingferBottomSheetShell(
      title: LingferStrings.reviewSourcePickerTitle,
      maxHeightFactor: 0.72,
      child: ListView.separated(
        shrinkWrap: true,
        itemCount: reviewable.length,
        separatorBuilder: (_, _) =>
            const SizedBox(height: LingferTokens.space12),
        itemBuilder: (context, index) {
          final bucket = reviewable[index];
          final subtitle = bucket.dueCount > 0
              ? '待复习 ${bucket.dueCount} · 学习中 ${bucket.learningCount}'
              : '学习中 ${bucket.learningCount} 个词';
          return LingferSurfaceCard(
            key: ValueKey<String>('review_source_option_${bucket.sourceKey}'),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            onTap: () {
              Navigator.of(context).pop();
              onSelectBucket(bucket);
            },
            child: Row(
              children: <Widget>[
                Icon(CupertinoIcons.book, size: 18, color: palette.brand),
                const SizedBox(width: LingferTokens.space12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        bucket.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: LingferTokens.bodySerifFamily,
                          color: palette.ink,
                          fontSize: LingferTokens.fontSizeBody,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: TextStyle(
                          color: palette.inkSecondary,
                          fontSize: LingferTokens.fontSizeCaption - 1,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  CupertinoIcons.chevron_right,
                  size: 16,
                  color: palette.inkSecondary,
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
