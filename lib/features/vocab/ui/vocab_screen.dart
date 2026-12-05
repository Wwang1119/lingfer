import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/providers.dart';
import '../../../core/db/vocab_dao.dart';
import '../../../shared/widgets/widgets.dart';
import '../../library/ui/library_screen.dart' show dueReviewCountStreamProvider;
import '../data/vocab_service.dart';
import 'vocab_detail_sheet.dart';

final vocabListStreamProvider = StreamProvider<List<VocabWithSource>>(
  (ref) => ref.watch(vocabDaoProvider).watchAllVocabWithSource(),
);

/// Vocabulary notebook tab (`T3.3`): due review header, date-grouped list,
/// swipe-to-delete, and tap-to-inspect/jump-to-source.
class VocabScreen extends ConsumerWidget {
  const VocabScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = LingferAppTheme.paletteOf(context);
    final vocabAsync = ref.watch(vocabListStreamProvider);
    final dueCount = ref.watch(dueReviewCountStreamProvider).asData?.value ?? 0;

    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: LingferTokens.space24),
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
              _DueReviewHeaderCard(
                dueCount: dueCount,
                onStartReview: dueCount > 0
                    ? () => context.push(LingferRoutes.review)
                    : null,
              ),
              const SizedBox(height: LingferTokens.space16),
              Expanded(
                child: vocabAsync.when(
                  loading: () =>
                      const Center(child: CupertinoActivityIndicator()),
                  error: (_, _) => const _EmptyVocabCard(),
                  data: (items) => items.isEmpty
                      ? const _EmptyVocabCard()
                      : _GroupedVocabList(items: items),
                ),
              ),
            ],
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
  const _EmptyVocabCard();

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return Center(
      child: LingferSurfaceCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              CupertinoIcons.bookmark,
              color: palette.brand,
              size: LingferTokens.space32,
            ),
            const SizedBox(height: LingferTokens.space12),
            Text(
              LingferStrings.noVocabTitle,
              style: TextStyle(
                color: palette.ink,
                fontSize: LingferTokens.fontSizeCardTitle,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: LingferTokens.space8),
            Text(
              LingferStrings.noVocabSubtitle,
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
    return ListView.builder(
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        final dateLabel = _formatDate(item.entry.createdAt);
        final prevDate =
            index > 0 ? _formatDate(items[index - 1].entry.createdAt) : null;
        final showHeader = dateLabel != prevDate;
        final briefSense = item.entry.contextSense.trim().isNotEmpty
            ? item.entry.contextSense
            : item.entry.dictSense.split('\n').first;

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
              child: Dismissible(
                key: ValueKey<String>(item.entry.id),
                direction: DismissDirection.endToStart,
                onDismissed: (_) {
                  ref.read(vocabServiceProvider).deleteVocab(item.entry.id);
                },
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.symmetric(
                    horizontal: LingferTokens.space16,
                  ),
                  decoration: BoxDecoration(
                    color: palette.danger,
                    borderRadius: BorderRadius.circular(LingferTokens.cardRadius),
                  ),
                  child: Icon(
                    CupertinoIcons.delete,
                    color: palette.onBrand,
                  ),
                ),
                child: LingferSurfaceCard(
                  padding: const EdgeInsets.all(LingferTokens.space12),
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
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 120),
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
              ),
            ),
          ],
        );
      },
    );
  }
}
