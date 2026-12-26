import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/app_database.dart';
import '../../../shared/widgets/selectable_action.dart';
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

  void _read() {
    HapticFeedback.lightImpact();
    onOpenBook();
  }

  void _review() {
    HapticFeedback.selectionClick();
    onOpenReview();
  }

  Widget _eyebrow(LingferPalette palette) => ExcludeSemantics(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: palette.brand,
            shape: BoxShape.circle,
          ),
          child: const SizedBox.square(dimension: 5.5),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            LingferStrings.continueReading,
            style: TextStyle(
              color: palette.inkSecondary,
              fontSize: LingferTokens.fontSizeCaption - .5,
              fontWeight: FontWeight.w600,
              letterSpacing: .5,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _due(LingferPalette p) {
    final label = LingferStrings.dueReviewBadge(dueReviewCount);
    return SelectableAction.button(
      label: label,
      onTap: _review,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
        child: Align(
          widthFactor: 1,
          heightFactor: 1,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: p.brand,
              borderRadius: BorderRadius.circular(LingferTokens.space8),
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: p.onBrand,
                fontSize: LingferTokens.fontSizeCaption,
                height: 1.3,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _byline(LingferPalette p, bool large) => ExcludeSemantics(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          book.title,
          maxLines: large ? 3 : 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: LingferTokens.bodySerifFamily,
            fontFamilyFallback: LingferTokens.displaySerifFallback,
            color: p.ink,
            fontSize: LingferTokens.fontSizeCardTitle + 1.5,
            fontWeight: FontWeight.w600,
            height: 1.26,
            letterSpacing: -.15,
          ),
        ),
        if (book.author.trim().isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            book.author.trim(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: LingferTokens.bodySerifFamily,
              fontFamilyFallback: LingferTokens.displaySerifFallback,
              color: p.inkSecondary,
              fontSize: LingferTokens.fontSizeCaption,
              letterSpacing: .1,
            ),
          ),
        ],
      ],
    ),
  );

  Widget _progress(LingferPalette p, double fraction, String label) =>
      ExcludeSemantics(
        child: Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: Container(
                  height: 4.5,
                  color: LingferTokens.segmentedTrackColor(p),
                  alignment: AlignmentDirectional.centerStart,
                  child: FractionallySizedBox(
                    widthFactor: fraction,
                    heightFactor: 1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: p.brand,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              label,
              style: TextStyle(
                color: p.inkSecondary,
                fontSize: LingferTokens.fontSizeCaption - .5,
                fontWeight: FontWeight.w500,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final progress = book.progressPercent;
    final pct = progress.isFinite ? progress.clamp(0.0, 1.0) : 0.0;
    final percent = '${(pct * 100).round()}%';
    final text = MediaQuery.textScalerOf(context).scale(16);
    final compact =
        MediaQuery.sizeOf(context).width <
        LingferTokens.compactOuterWidthBreakpoint;
    final width = compact ? 68.0 : 78.0;
    final padding = compact ? 14.0 : 18.0;
    return SelectableAction.button(
      label: LingferShelfStrings.resumeLabel(book.title, book.author, percent),
      onTap: _read,
      explicitChildren: true,
      child: LingferSurfaceCard(
        padding: EdgeInsets.all(padding),
        child: LayoutBuilder(
          builder: (context, box) {
            final showCover = box.maxWidth - width - padding >= text * 10;
            return Row(
              children: [
                if (showCover) ...[
                  ExcludeSemantics(
                    child: SizedBox(
                      width: width,
                      child: GeneratedBookCover(
                        title: book.title,
                        author: book.author,
                        coverPath: book.coverPath,
                        sourceType: book.sourceType,
                      ),
                    ),
                  ),
                  SizedBox(width: padding),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: LingferTokens.space8,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _eyebrow(palette),
                          if (dueReviewCount > 0) _due(palette),
                        ],
                      ),
                      if (dueReviewCount <= 0) const SizedBox(height: 8),
                      _byline(palette, text >= 22),
                      const SizedBox(height: 14),
                      _progress(palette, pct, percent),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
