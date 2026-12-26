import 'package:flutter/cupertino.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/tables.dart';
import '../../../shared/widgets/widgets.dart';
import '../domain/vocab_notebook.dart';
import 'notebook_search.dart';
import 'vocab_source_picker_sheet.dart';

class NotebookHeader extends StatelessWidget {
  const NotebookHeader({
    required this.data,
    required this.compact,
    required this.short,
    required this.dueCount,
    required this.status,
    required this.onStatus,
    required this.buckets,
    required this.selected,
    required this.onSource,
    required this.onStart,
    required this.onReviewSource,
    required this.search,
    required this.onQuery,
    required this.onToggleSearch,
    required this.count,
    super.key,
  });
  final bool compact, short;
  final VocabNotebook data;
  final int? dueCount;
  final String status;
  final ValueChanged<String> onStatus;
  final List<VocabSourceBucket> buckets;
  final String? selected;
  final ValueChanged<String?> onSource;
  final VoidCallback onStart;
  final VoidCallback? onReviewSource;
  final TextEditingController? search;
  final ValueChanged<String> onQuery;
  final VoidCallback onToggleSearch;
  final int? count;

  Widget _title(BuildContext context, LingferPalette palette) {
    if (search != null) {
      final short =
          MediaQuery.sizeOf(context).width < 360 ||
          MediaQuery.textScalerOf(context).scale(16) > 19;
      return NotebookSearch(
        fieldKey: const Key('notebook_search_field'),
        controller: search!,
        autofocus: true,
        hint: short
            ? LingferVocabStrings.searchHintShort
            : LingferVocabStrings.searchHint,
        onChanged: onQuery,
        onCancel: onToggleSearch,
      );
    }
    return Row(
      children: [
        Expanded(
          child: Text(
            LingferStrings.tabVocab,
            style: LingferTokens.largeDisplayTitleStyle(palette),
          ),
        ),
        CupertinoButton(
          key: const Key('notebook_search_open'),
          padding: EdgeInsets.zero,
          minimumSize: const Size(48, 48),
          onPressed: onToggleSearch,
          child: Icon(
            CupertinoIcons.search,
            color: palette.brand,
            semanticLabel: LingferVocabStrings.search,
          ),
        ),
      ],
    );
  }

  Widget _scope(BuildContext context, LingferPalette palette) {
    final lookup = buckets.where((b) => b.sourceKey == selected).firstOrNull;
    final statusName = status == VocabStatus.learning
        ? LingferStrings.vocabTabLearningLabel
        : LingferStrings.vocabTabMasteredLabel;
    final label = [
      statusName,
      if (lookup != null) lookup.title,
      if (count != null) LingferVocabStrings.resultCount(count!),
    ].join(' · ');
    return Semantics(
      liveRegion: true,
      child: CupertinoButton(
        padding: EdgeInsets.zero,
        minimumSize: const Size(48, 48),
        onPressed: () => FocusScope.of(context).unfocus(),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: palette.inkSecondary,
                  fontSize: LingferTokens.fontSizeCaption,
                ),
              ),
            ),
            Icon(
              CupertinoIcons.slider_horizontal_3,
              color: palette.brand,
              size: 18,
              semanticLabel: LingferVocabStrings.showFilters,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    const gap = SizedBox(height: LingferTokens.space12);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!compact || !short) gap,
        _title(context, palette),
        if (compact) ...[
          if (!short)
            _scope(context, palette)
          else
            const SizedBox(height: LingferTokens.space4),
        ] else ...[
          gap,
          LingferEditorialSegmentedBar<String>(
            value: status,
            items: [
              EditorialSegmentItem(
                value: VocabStatus.learning,
                label: LingferStrings.vocabTabLearningLabel,
                countBadge: data.learningCount,
              ),
              EditorialSegmentItem(
                value: VocabStatus.mastered,
                label: LingferStrings.vocabTabMasteredLabel,
                countBadge: data.masteredCount,
              ),
            ],
            onChanged: onStatus,
          ),
          if (search == null && dueCount != null) ...[
            gap,
            VocabDueReviewHeaderCard(
              dueCount: dueCount!,
              onStartReview: dueCount! > 0 ? onStart : null,
              onReviewBySource: onReviewSource,
            ),
          ],
          if (buckets.isNotEmpty) ...[
            gap,
            VocabSourceFilterStrip(
              buckets: buckets,
              selectedSourceKey: selected,
              onSelectSource: onSource,
            ),
          ],
          gap,
          if (search != null && count != null)
            Semantics(
              liveRegion: true,
              child: Text(
                LingferVocabStrings.resultCount(count!),
                style: TextStyle(
                  color: palette.inkSecondary,
                  fontSize: LingferTokens.fontSizeCaption,
                ),
              ),
            ),
        ],
      ],
    );
  }
}
