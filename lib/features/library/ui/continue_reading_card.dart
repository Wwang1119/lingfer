import 'package:flutter/cupertino.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/app_database.dart';
import '../../../shared/widgets/widgets.dart';

/// Top hero card on the bookshelf showing the most recently opened book
/// and a pill badge for today's due vocabulary reviews (`T2.2`).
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

    return LingferSurfaceCard(
      onTap: onOpenBook,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 76,
            child: GeneratedBookCover(
              title: book.title,
              author: book.author,
              coverPath: book.coverPath,
              sourceType: book.sourceType,
            ),
          ),
          const SizedBox(width: LingferTokens.space16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Wrap(
                  spacing: LingferTokens.space8,
                  runSpacing: LingferTokens.space4,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    Text(
                      LingferStrings.continueReading,
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        color: palette.inkSecondary,
                        fontSize: LingferTokens.fontSizeCaption,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (dueReviewCount > 0)
                      GestureDetector(
                        onTap: onOpenReview,
                        child: LingferLevelBadge(
                          label: LingferStrings.dueReviewBadge(dueReviewCount),
                          highlighted: true,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: LingferTokens.space8),
                Text(
                  book.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: LingferTokens.bodySerifFamily,
                    color: palette.ink,
                    fontSize: LingferTokens.fontSizeCardTitle,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: LingferTokens.space4),
                Text(
                  book.author,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: palette.inkSecondary,
                    fontSize: LingferTokens.fontSizeCaption,
                  ),
                ),
                const SizedBox(height: LingferTokens.space12),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: ClipRRect(
                        borderRadius:
                            BorderRadius.circular(LingferTokens.space4),
                        child: Container(
                          height: LingferTokens.space4,
                          color: palette.divider,
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor: pct,
                            child: Container(color: palette.brand),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: LingferTokens.space8),
                    Text(
                      '${(pct * 100).round()}%',
                      style: TextStyle(
                        color: palette.inkSecondary,
                        fontSize: LingferTokens.fontSizeCaption,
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
