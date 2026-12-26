import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';

import '../domain/vocab_notebook.dart';
import 'notebook_search.dart';

export '../domain/vocab_notebook.dart' show VocabSourceBucket;
export 'vocab_due_review_header_card.dart' show VocabDueReviewHeaderCard;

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

  Widget _chip(
    BuildContext context, {
    required Key chipKey,
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    final palette = LingferAppTheme.paletteOf(context);
    return Semantics(
      button: true,
      selected: active,
      inMutuallyExclusiveGroup: true,
      child: CupertinoButton(
        key: chipKey,
        padding: EdgeInsets.zero,
        minimumSize: const Size(48, 48),
        onPressed: () {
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

  @override
  Widget build(BuildContext context) {
    if (buckets.isEmpty) return const SizedBox.shrink();
    final scaled = MediaQuery.textScalerOf(
      context,
    ).scale(LingferTokens.fontSizeCaption - 1);
    return SizedBox(
      height: (scaled * 1.32 + 18).clamp(48, double.infinity),
      child: ListView.separated(
        primary: false,
        scrollDirection: Axis.horizontal,
        separatorBuilder: (_, _) => const SizedBox(width: LingferTokens.space8),
        itemCount: buckets.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return _chip(
              context,
              chipKey: const Key('vocab_source_chip_all'),
              label: LingferStrings.reviewAllSourcesFilter,
              active: selectedSourceKey == null,
              onTap: () => onSelectSource(null),
            );
          }
          final b = buckets[index - 1];
          return _chip(
            context,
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

class VocabSourcePickerSheet extends StatefulWidget {
  const VocabSourcePickerSheet({required this.buckets, super.key});
  final List<VocabSourceBucket> buckets;
  @override
  State<VocabSourcePickerSheet> createState() => _SourcePickerState();
}

class _SourcePickerState extends State<VocabSourcePickerSheet> {
  final _filter = TextEditingController();
  String _query = '';
  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final visible = widget.buckets
        .where(
          (b) =>
              b.learningCount > 0 &&
              (_query.isEmpty || foldNotebookQuery(b.title).contains(_query)),
        )
        .toList();
    return LingferBottomSheetShell(
      title: LingferStrings.reviewSourcePickerTitle,
      maxHeightFactor: .78,
      child: CustomScrollView(
        shrinkWrap: true,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          if (widget.buckets.length > 5)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(bottom: LingferTokens.space12),
                child: NotebookSearch(
                  controller: _filter,
                  hint: LingferVocabStrings.sourceSearchHint,
                  onChanged: (value) =>
                      setState(() => _query = foldNotebookQuery(value)),
                  onCancel: () => Navigator.pop(context),
                ),
              ),
            ),
          if (visible.isEmpty)
            SliverToBoxAdapter(
              child: Text(
                LingferVocabStrings.noResults,
                style: TextStyle(
                  color: LingferAppTheme.paletteOf(context).inkSecondary,
                ),
              ),
            )
          else
            SliverList.builder(
              itemCount: visible.length,
              itemBuilder: (context, index) => _option(visible[index]),
            ),
        ],
      ),
    );
  }

  Widget _option(VocabSourceBucket bucket) {
    final palette = LingferAppTheme.paletteOf(context);
    return CupertinoButton(
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.only(bottom: LingferTokens.space12),
      onPressed: () => Navigator.pop(context, bucket),
      child: LingferSurfaceCard(
        key: ValueKey<String>('review_source_option_${bucket.sourceKey}'),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: LingferTokens.bodySerifFamily,
                      fontFamilyFallback: LingferTokens.mixedTextFallback,
                      color: palette.ink,
                      fontSize: LingferTokens.fontSizeBody,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    LingferVocabStrings.sourceCounts(
                      bucket.dueCount,
                      bucket.learningCount,
                    ),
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
      ),
    );
  }
}
