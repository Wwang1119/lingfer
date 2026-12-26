import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/vocab_dao.dart';
import '../../../shared/widgets/widgets.dart';

export 'vocab_due_review_header_card.dart' show VocabDueReviewHeaderCard;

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
    final isDue =
        isLearning &&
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
      return Semantics(
        button: true,
        selected: active,
        inMutuallyExclusiveGroup: true,
        child: GestureDetector(
          key: chipKey,
          behavior: HitTestBehavior.opaque,
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: Container(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width * .82,
            ),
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
            child: Center(
              widthFactor: 1,
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: active ? palette.brand : palette.inkSecondary,
                  fontSize: LingferTokens.fontSizeCaption - 1,
                  height: 1.32,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      );
    }

    final scaled = MediaQuery.textScalerOf(
      context,
    ).scale(LingferTokens.fontSizeCaption - 1);
    return SizedBox(
      height: (scaled * 1.32 + 18).clamp(44, double.infinity),
      child: ListView.separated(
        primary: false,
        scrollDirection: Axis.horizontal,
        separatorBuilder: (_, _) => const SizedBox(width: LingferTokens.space8),
        itemCount: buckets.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return buildChip(
              chipKey: const Key('vocab_source_chip_all'),
              label: LingferStrings.reviewAllSourcesFilter,
              active: selectedSourceKey == null,
              onTap: () => onSelectSource(null),
            );
          }
          final b = buckets[index - 1];
          return buildChip(
            chipKey: ValueKey<String>('vocab_source_chip_${b.sourceKey}'),
            label: '${b.title} · ${b.totalCount}',
            active: selectedSourceKey == b.sourceKey,
            onTap: () => onSelectSource(
              selectedSourceKey == b.sourceKey ? null : b.sourceKey,
            ),
          );
        },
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
    final reviewable = buckets
        .where((b) => b.learningCount > 0)
        .toList(growable: false);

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
