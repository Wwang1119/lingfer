import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/providers.dart';
import '../../../core/db/tables.dart';
import '../../../core/db/vocab_dao.dart';
import '../../../shared/widgets/widgets.dart';
import '../../library/ui/library_screen.dart' show dueReviewCountStreamProvider;
import '../data/vocab_service.dart';
import 'vocab_list_widgets.dart';

final vocabListStreamProvider = StreamProvider<List<VocabWithSource>>(
  (ref) => ref.watch(vocabDaoProvider).watchAllVocabWithSource(),
);

/// Vocabulary notebook tab (`T3.3` & `A3`): editorial display heading,
/// paper-harmonized `学习中 | 已掌握` sliding filter with tabular count pills,
/// serene due-review header, and date-grouped word cards.
class VocabScreen extends ConsumerStatefulWidget {
  const VocabScreen({super.key});

  @override
  ConsumerState<VocabScreen> createState() => _VocabScreenState();
}

class _VocabScreenState extends ConsumerState<VocabScreen> {
  String _activeStatus = VocabStatus.learning;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(vocabServiceProvider).repairEmptySentences();
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final vocabAsync = ref.watch(vocabListStreamProvider);
    final dueCount = ref.watch(dueReviewCountStreamProvider).asData?.value ?? 0;
    final allItems = vocabAsync.asData?.value ?? const <VocabWithSource>[];
    final learningItems =
        allItems.where((e) => !e.isMastered).toList(growable: false);
    final masteredItems =
        allItems.where((e) => e.isMastered).toList(growable: false);
    final visibleItems = _activeStatus == VocabStatus.mastered
        ? masteredItems
        : learningItems;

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
              padding: const EdgeInsets.symmetric(
                horizontal: LingferTokens.space24,
              ),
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
                        countBadge: masteredItems.length,
                      ),
                    ],
                    onChanged: (val) => setState(() => _activeStatus = val),
                  ),
                  const SizedBox(height: LingferTokens.space16),
                  VocabDueReviewHeaderCard(
                    dueCount: dueCount,
                    onStartReview: dueCount > 0
                        ? () => context.push(LingferRoutes.review)
                        : null,
                  ),
                  const SizedBox(height: LingferTokens.space16),
                  Expanded(
                    child: vocabAsync.isLoading
                        ? const Center(child: CupertinoActivityIndicator())
                        : visibleItems.isEmpty
                            ? Padding(
                                padding: EdgeInsets.only(
                                  bottom:
                                      LingferTokens.floatingNavClearance(context),
                                ),
                                child: EmptyVocabPlaceholderCard(
                                  isMasteredTab:
                                      _activeStatus == VocabStatus.mastered,
                                ),
                              )
                            : GroupedVocabList(items: visibleItems),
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
