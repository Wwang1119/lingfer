import 'package:flutter/cupertino.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/review_round.dart';

class ReviewProgress extends StatelessWidget {
  const ReviewProgress({required this.round, required this.title, super.key});
  final ReviewRound? round;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final quiz = round;
    final source = title?.trim() ?? '';
    final active = quiz != null && !quiz.isFinished;
    final completed = quiz?.completedUniqueCount ?? 0;
    final total = quiz?.totalUnique ?? 0;
    final counter = active
        ? '${completed + 1} / $total'
        : (source.isEmpty ? LingferStrings.startReview : source);
    final retry = active && quiz.isCurrentRequeued;
    return Semantics(
      header: true,
      liveRegion: active,
      excludeSemantics: true,
      label: [
        if (active)
          LingferVocabStrings.reviewProgress(completed + 1, total)
        else
          counter,
        if (retry) LingferStrings.reviewRequeueBadge,
        if (active && source.isNotEmpty) source,
      ].join('，'),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              counter,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: LingferAppTheme.paletteOf(context).ink,
                fontSize: LingferTokens.fontSizeCardTitle,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (active && (retry || source.isNotEmpty)) ...[
            const SizedBox(width: LingferTokens.space8),
            Flexible(
              child: LingferLevelBadge(
                label: retry ? LingferStrings.reviewRequeueBadge : source,
                highlighted: retry,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class ReviewSummaryView extends StatelessWidget {
  const ReviewSummaryView({
    super.key,
    required this.fromSource,
    required this.total,
    required this.remembered,
    required this.onDone,
  });

  final bool fromSource;
  final int total;
  final int remembered;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return Center(
      child: SingleChildScrollView(
        child: LingferSurfaceCard(
          padding: const EdgeInsets.all(LingferTokens.space24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                CupertinoIcons.checkmark_seal_fill,
                color: palette.brand,
                size: LingferTokens.space32,
              ),
              const SizedBox(height: LingferTokens.space16),
              Text(
                LingferStrings.reviewCompleteTitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: palette.ink,
                  fontSize: LingferTokens.fontSizePageTitle,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: LingferTokens.space8),
              Text(
                total == 0
                    ? (fromSource
                          ? LingferVocabStrings.noReviewsFromSource
                          : LingferStrings.noReviewDue)
                    : LingferStrings.reviewSummaryStats(total, remembered),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: palette.inkSecondary,
                  fontSize: LingferTokens.fontSizeBody,
                ),
              ),
              const SizedBox(height: LingferTokens.space24),
              LingferPrimaryButton(
                label: LingferStrings.backToVocab,
                onPressed: onDone,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
