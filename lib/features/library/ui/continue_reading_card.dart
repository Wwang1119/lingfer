import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/app_database.dart';
import '../../../shared/widgets/widgets.dart';

/// Top editorial hero card on the bookshelf showing the most recently opened
/// book and a pill badge for today's due vocabulary reviews (`T2.2`).
class ContinueReadingCard extends StatelessWidget {
  const ContinueReadingCard({
    required this.book,
    required this.dueReviewCount,
    required this.onOpenBook,
    required this.onOpenReview,
    super.key,
  });

  final Book book;
  final int dueReviewCount;
  final VoidCallback onOpenBook;
  final VoidCallback onOpenReview;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final pct = book.progressPercent.clamp(0.0, 1.0);
    final largeText = MediaQuery.textScalerOf(context).scale(16) >= 22;
    final isCompact =
        MediaQuery.sizeOf(context).width <
        LingferTokens.compactOuterWidthBreakpoint;

    return LingferSurfaceCard(
      padding: EdgeInsets.all(isCompact ? 14 : 18),
      onTap: () {
        HapticFeedback.lightImpact();
        onOpenBook();
      },
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          if (!largeText || MediaQuery.sizeOf(context).width >= 530) ...[
            ExcludeSemantics(
              child: SizedBox(
                width: isCompact ? 68 : 78,
                child: GeneratedBookCover(
                  title: book.title,
                  author: book.author,
                  coverPath: book.coverPath,
                  sourceType: book.sourceType,
                ),
              ),
            ),
            SizedBox(width: isCompact ? 14 : 18),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    spacing: LingferTokens.space8,
                    runSpacing: LingferTokens.space4,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Container(
                            width: 5.5,
                            height: 5.5,
                            decoration: BoxDecoration(
                              color: palette.brand,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            LingferStrings.continueReading,
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(
                              color: palette.inkSecondary,
                              fontSize: LingferTokens.fontSizeCaption - 0.5,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                      if (dueReviewCount > 0)
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            onOpenReview();
                          },
                          child: LingferLevelBadge(
                            label: LingferStrings.dueReviewBadge(
                              dueReviewCount,
                            ),
                            highlighted: true,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  book.title,
                  maxLines: largeText ? 3 : 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: LingferTokens.bodySerifFamily,
                    fontFamilyFallback: LingferTokens.displaySerifFallback,
                    color: palette.ink,
                    fontSize: LingferTokens.fontSizeCardTitle + 1.5,
                    fontWeight: FontWeight.w600,
                    height: 1.26,
                    letterSpacing: -0.15,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  book.author,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: LingferTokens.bodySerifFamily,
                    fontFamilyFallback: LingferTokens.displaySerifFallback,
                    color: palette.inkSecondary,
                    fontSize: LingferTokens.fontSizeCaption,
                    letterSpacing: 0.1,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: Container(
                          height: 4.5,
                          color: LingferTokens.segmentedTrackColor(palette),
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor: pct,
                            heightFactor: 1.0,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: palette.brand,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '${(pct * 100).round()}%',
                      style: TextStyle(
                        color: palette.inkSecondary,
                        fontSize: LingferTokens.fontSizeCaption - 0.5,
                        fontWeight: FontWeight.w500,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
