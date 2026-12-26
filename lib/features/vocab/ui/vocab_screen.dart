import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/providers.dart';
import '../../../core/db/tables.dart';
import '../../../core/db/vocab_dao.dart';
import '../../../shared/widgets/widgets.dart';
import '../../library/ui/library_screen.dart' show dueReviewCountStreamProvider;
import '../data/vocab_service.dart';
import 'vocab_list_widgets.dart';
import 'vocab_source_picker_sheet.dart';

final vocabListStreamProvider = StreamProvider<List<VocabWithSource>>(
  (ref) => ref.watch(vocabDaoProvider).watchAllVocabWithSource(),
);

final standaloneKnownProfilesProvider = StreamProvider<List<VocabProfile>>(
  (ref) => ref.watch(vocabDaoProvider).watchStandaloneKnownProfiles(),
);

/// Vocabulary notebook tab (`T3.3`, `A3`, & `L1`):
/// - `学习中 | 已掌握` segmented filter;
/// - Dual review entries: `今天待复习` and `按来源` (`L1.3`);
/// - Source paper/book filter strip + multi-context word cards.
class VocabScreen extends ConsumerStatefulWidget {
  const VocabScreen({super.key});

  @override
  ConsumerState<VocabScreen> createState() => _VocabScreenState();
}

class _VocabScreenState extends ConsumerState<VocabScreen> {
  String _activeStatus = VocabStatus.learning;
  String? _selectedSourceKey;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(vocabServiceProvider)
          .repairEmptySentences()
          .catchError((Object _) => 0);
    });
  }

  void _handleReviewBySource(List<VocabSourceBucket> buckets) {
    final reviewable = buckets
        .where((b) => b.learningCount > 0)
        .toList(growable: false);
    if (reviewable.isEmpty) return;

    if (_selectedSourceKey != null) {
      for (final b in reviewable) {
        if (b.sourceKey == _selectedSourceKey) {
          context.push(
            LingferRoutes.reviewPath(
              sourceKey: b.sourceKey,
              sourceTitle: b.title,
            ),
          );
          return;
        }
      }
    }

    LingferBottomSheetShell.show<void>(
      context: context,
      useRootNavigator: true,
      builder: (_) => VocabSourcePickerSheet(
        buckets: reviewable,
        onSelectBucket: (b) => context.push(
          LingferRoutes.reviewPath(
            sourceKey: b.sourceKey,
            sourceTitle: b.title,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final vocabAsync = ref.watch(vocabListStreamProvider);
    final dueCount = ref.watch(dueReviewCountStreamProvider).asData?.value ?? 0;
    final allItems = vocabAsync.asData?.value ?? const <VocabWithSource>[];
    final knownAsync = ref.watch(standaloneKnownProfilesProvider);
    final standaloneKnown = knownAsync.asData?.value ?? const <VocabProfile>[];
    final sourceBuckets = buildVocabSourceBuckets(allItems);
    final selected = sourceBuckets.any((b) => b.sourceKey == _selectedSourceKey)
        ? _selectedSourceKey
        : null;
    final hasReviewableSources = sourceBuckets.any((b) => b.learningCount > 0);

    final learningItems = allItems
        .where((e) => !e.isMastered)
        .toList(growable: false);
    final masteredItems = allItems
        .where((e) => e.isMastered)
        .toList(growable: false);
    final isMasteredTab = _activeStatus == VocabStatus.mastered;
    final statusItems = isMasteredTab ? masteredItems : learningItems;
    final visibleItems = selected == null
        ? statusItems
        : statusItems
              .where((e) => e.allSourceKeys.contains(selected))
              .toList(growable: false);
    final visibleStandaloneKnown = !isMasteredTab
        ? const <VocabProfile>[]
        : (selected == null
              ? standaloneKnown
              : standaloneKnown
                    .where((k) => k.lastBookId == selected)
                    .toList(growable: false));

    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: LingferTokens.tabletPageMaxWidth,
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: LingferTokens.pageHorizontalPadding(context),
              ),
              child: CustomScrollView(
                key: const PageStorageKey<String>('vocab_scroll'),
                primary: true,
                slivers: [
                  SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        const SizedBox(height: LingferTokens.space16),
                        Text(
                          LingferStrings.tabVocab,
                          style: LingferTokens.largeDisplayTitleStyle(palette),
                        ),
                        const SizedBox(height: LingferTokens.space16),
                        LingferEditorialSegmentedBar<String>(
                          value: _activeStatus,
                          items: <EditorialSegmentItem<String>>[
                            EditorialSegmentItem<String>(
                              value: VocabStatus.learning,
                              label: LingferStrings.vocabTabLearningLabel,
                              countBadge: learningItems.length,
                            ),
                            EditorialSegmentItem<String>(
                              value: VocabStatus.mastered,
                              label: LingferStrings.vocabTabMasteredLabel,
                              countBadge:
                                  masteredItems.length + standaloneKnown.length,
                            ),
                          ],
                          onChanged: (val) =>
                              setState(() => _activeStatus = val),
                        ),
                        const SizedBox(height: LingferTokens.space12),
                        VocabDueReviewHeaderCard(
                          dueCount: dueCount,
                          onStartReview: dueCount > 0
                              ? () => context.push(LingferRoutes.review)
                              : null,
                          onReviewBySource: hasReviewableSources
                              ? () => _handleReviewBySource(sourceBuckets)
                              : null,
                        ),
                        if (sourceBuckets.isNotEmpty) ...<Widget>[
                          const SizedBox(height: LingferTokens.space12),
                          VocabSourceFilterStrip(
                            buckets: sourceBuckets,
                            selectedSourceKey: selected,
                            onSelectSource: (key) =>
                                setState(() => _selectedSourceKey = key),
                          ),
                        ],
                        const SizedBox(height: LingferTokens.space12),
                      ],
                    ),
                  ),
                  if (vocabAsync.hasError ||
                      (isMasteredTab && knownAsync.hasError))
                    SliverToBoxAdapter(
                      child: Column(
                        children: [
                          const Text('暂时无法读取生词，请稍后重试。'),
                          CupertinoButton(
                            onPressed: () {
                              ref.invalidate(vocabListStreamProvider);
                              ref.invalidate(standaloneKnownProfilesProvider);
                            },
                            child: const Text(LingferStrings.retry),
                          ),
                        ],
                      ),
                    )
                  else if (vocabAsync.isLoading ||
                      (isMasteredTab && knownAsync.isLoading))
                    const SliverToBoxAdapter(
                      child: Center(child: CupertinoActivityIndicator()),
                    )
                  else if (visibleItems.isEmpty &&
                      visibleStandaloneKnown.isEmpty)
                    SliverToBoxAdapter(
                      child: EmptyVocabPlaceholderCard(
                        isMasteredTab: isMasteredTab,
                      ),
                    )
                  else
                    GroupedVocabList(
                      items: visibleItems,
                      standaloneKnownProfiles: visibleStandaloneKnown,
                    ),
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: LingferTokens.floatingNavClearance(context),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
