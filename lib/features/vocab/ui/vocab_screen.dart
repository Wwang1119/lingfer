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
import 'vocab_detail_sheet.dart';

final vocabListStreamProvider = StreamProvider<List<VocabWithSource>>(
  (ref) => ref.watch(vocabDaoProvider).watchAllVocabWithSource(),
);

/// Vocabulary notebook tab (`T3.3` & `A3`): due review header (`learning` only),
/// `学习中 | 已掌握` segmented filter, date-grouped list, and one-tap relearn.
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
                style: TextStyle(
                  color: palette.ink,
                  fontSize: LingferTokens.fontSizeLargeTitle,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: LingferTokens.space16),
              CupertinoSlidingSegmentedControl<String>(
                groupValue: _activeStatus,
                children: <String, Widget>{
                  VocabStatus.learning: Text(
                    LingferStrings.vocabTabLearning(learningItems.length),
                  ),
                  VocabStatus.mastered: Text(
                    LingferStrings.vocabTabMastered(masteredItems.length),
                  ),
                },
                onValueChanged: (val) {
                  if (val != null) {
                    setState(() => _activeStatus = val);
                  }
                },
              ),
              const SizedBox(height: LingferTokens.space16),
              _DueReviewHeaderCard(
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
                              bottom: LingferTokens.floatingNavClearance(context),
                            ),
                            child: _EmptyVocabCard(
                              isMasteredTab:
                                  _activeStatus == VocabStatus.mastered,
                            ),
                          )
                        : _GroupedVocabList(items: visibleItems),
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

class _DueReviewHeaderCard extends StatelessWidget {
  const _DueReviewHeaderCard({
    required this.dueCount,
    this.onStartReview,
  });

  final int dueCount;
  final VoidCallback? onStartReview;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return LingferSurfaceCard(
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  LingferStrings.dueReviewHeader(dueCount),
                  style: TextStyle(
                    color: palette.ink,
                    fontSize: LingferTokens.fontSizeCardTitle,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (dueCount == 0) ...<Widget>[
                  const SizedBox(height: LingferTokens.space4),
                  Text(
                    LingferStrings.noReviewDue,
                    style: TextStyle(
                      color: palette.inkSecondary,
                      fontSize: LingferTokens.fontSizeCaption,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: LingferTokens.space12),
          LingferPrimaryButton(
            label: LingferStrings.startReview,
            expand: false,
            onPressed: onStartReview,
          ),
        ],
      ),
    );
  }
}

class _EmptyVocabCard extends StatelessWidget {
  const _EmptyVocabCard({required this.isMasteredTab});

  final bool isMasteredTab;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return Center(
      child: LingferSurfaceCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              isMasteredTab
                  ? CupertinoIcons.checkmark_seal
                  : CupertinoIcons.bookmark,
              color: palette.brand,
              size: LingferTokens.space32,
            ),
            const SizedBox(height: LingferTokens.space12),
            Text(
              isMasteredTab
                  ? LingferStrings.noMasteredVocabTitle
                  : LingferStrings.noVocabTitle,
              style: TextStyle(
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
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GroupedVocabList extends ConsumerWidget {
  const _GroupedVocabList({required this.items});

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
        padding: EdgeInsets.only(bottom: bottomPad),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: LingferTokens.space12,
          crossAxisSpacing: LingferTokens.space16,
          mainAxisExtent: 86,
        ),
        itemCount: items.length,
        itemBuilder: (context, index) => _VocabListTile(item: items[index]),
      );
    }

    return ListView.builder(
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
                child: Text(
                  dateLabel,
                  style: TextStyle(
                    color: palette.inkSecondary,
                    fontSize: LingferTokens.fontSizeCaption,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(bottom: LingferTokens.space8),
              child: _VocabListTile(item: item),
            ),
          ],
        );
      },
    );
  }
}

class _VocabListTile extends ConsumerWidget {
  const _VocabListTile({required this.item});

  final VocabWithSource item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = LingferAppTheme.paletteOf(context);
    final briefSense = item.entry.contextSense.trim().isNotEmpty
        ? item.entry.contextSense
        : item.entry.dictSense.split('\n').first;

    return Dismissible(
      key: ValueKey<String>(item.entry.id),
      direction: DismissDirection.endToStart,
      onDismissed: (_) =>
          ref.read(vocabServiceProvider).deleteVocab(item.entry.id),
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
        padding: const EdgeInsets.all(LingferTokens.space16),
        onTap: () => LingferBottomSheetShell.show<void>(
          context: context,
          builder: (_) => VocabDetailSheet(
            item: item,
            onJumpToSource: item.bookExists
                ? () => context.push(
                      LingferRoutes.readerPath(
                        item.entry.bookId,
                        paragraphId: item.entry.paragraphId,
                      ),
                    )
                : null,
          ),
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    item.entry.lemma,
                    style: TextStyle(
                      fontFamily: LingferTokens.bodySerifFamily,
                      color: palette.ink,
                      fontSize: LingferTokens.fontSizeCardTitle,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: LingferTokens.space4),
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
            if (item.isMastered)
              CupertinoButton(
                padding: const EdgeInsets.symmetric(
                  horizontal: LingferTokens.space12,
                  vertical: LingferTokens.space8,
                ),
                minimumSize: const Size(48, 40),
                onPressed: () =>
                    ref.read(vocabServiceProvider).relearnVocabEntry(item.entry),
                child: Text(
                  LingferStrings.relearnAction,
                  style: TextStyle(
                    color: palette.brand,
                    fontSize: LingferTokens.fontSizeCaption,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              )
            else
              Flexible(
                child: Text(
                  item.bookTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: palette.inkSecondary,
                    fontSize: LingferTokens.fontSizeCaption,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
