import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';

/// Keep the exact due count visible at large font sizes. On narrow screens
/// let the actions move below the heading or to two full-width rows.
class VocabDueReviewHeaderCard extends StatelessWidget {
  const VocabDueReviewHeaderCard({
    required this.dueCount,
    this.onStartReview,
    this.onReviewBySource,
    super.key,
  });

  final int dueCount;
  final VoidCallback? onStartReview;
  final VoidCallback? onReviewBySource;

  double _widthOf(BuildContext context, String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    );
    try {
      painter.layout();
      return painter.width.ceilToDouble();
    } finally {
      painter.dispose();
    }
  }

  Widget _buildBySourceButton(LingferPalette palette) {
    return GestureDetector(
      key: const Key('vocab_review_by_source_button'),
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onReviewBySource!();
      },
      child: Container(
        constraints: const BoxConstraints(minHeight: 46),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: palette.background,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: palette.divider),
        ),
        child: Text(
          LingferStrings.reviewBySourceAction,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: palette.brand,
            fontSize: LingferTokens.fontSizeCaption + 0.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildStartReviewButton(LingferPalette palette) {
    final enabled = onStartReview != null;
    return GestureDetector(
      key: const Key('vocab_start_review_button'),
      behavior: HitTestBehavior.opaque,
      onTap: enabled
          ? () {
              HapticFeedback.lightImpact();
              onStartReview!();
            }
          : null,
      child: Container(
        constraints: const BoxConstraints(minHeight: 46),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: palette.brand,
          borderRadius: BorderRadius.circular(11),
          boxShadow: enabled && palette.brightness == Brightness.light
              ? const <BoxShadow>[
                  BoxShadow(
                    color: LingferTokens.buttonShadowLight,
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
                ]
              : const <BoxShadow>[],
        ),
        child: Text(
          LingferStrings.startReview,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: palette.onBrand,
            fontSize: LingferTokens.fontSizeCaption + 0.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final isDark = palette.brightness == Brightness.dark;
    final hasDue = dueCount > 0;
    final showBySource = onReviewBySource != null;
    final iconBg = hasDue ? LingferTokens.amberTint : LingferTokens.successTint;
    final iconColor = hasDue ? palette.revisit : palette.success;
    final titleText = LingferStrings.dueReviewHeader(dueCount);
    final titleStyle = TextStyle(
      color: palette.ink,
      fontSize: LingferTokens.fontSizeBody - 0.5,
      fontWeight: FontWeight.w600,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        const buttonStyle = TextStyle(
          fontSize: LingferTokens.fontSizeCaption + .5,
          fontWeight: FontWeight.w600,
        );
        final width = constraints.maxWidth - 34;
        final titleWidth = _widthOf(context, titleText, titleStyle);
        final bySource = showBySource
            ? _widthOf(
                    context,
                    LingferStrings.reviewBySourceAction,
                    buttonStyle,
                  ) +
                  30
            : 0.0;
        final start = hasDue
            ? _widthOf(context, LingferStrings.startReview, buttonStyle) + 34
            : 0.0;
        final canShowIcon = width >= titleWidth + 52;
        final singleRow = width >= titleWidth + 52 + bySource + start + 24;
        final stackButtons = bySource + start + 10 > width;
        final headerRow = Row(
          children: <Widget>[
            if (canShowIcon) ...[
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: isDark ? iconBg.withValues(alpha: 0.25) : iconBg,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  hasDue
                      ? CupertinoIcons.sparkles
                      : CupertinoIcons.checkmark_seal,
                  size: 19,
                  color: iconColor,
                ),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    titleText,
                    key: const Key('vocab_due_review_header_title'),
                    style: titleStyle,
                  ),
                  if (!hasDue) ...<Widget>[
                    const SizedBox(height: 2.5),
                    Text(
                      LingferStrings.noReviewDueSubtitle,
                      style: TextStyle(
                        color: palette.inkSecondary,
                        fontSize: LingferTokens.fontSizeCaption - 0.5,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (singleRow) ...<Widget>[
              if (showBySource) ...<Widget>[
                const SizedBox(width: LingferTokens.space8),
                _buildBySourceButton(palette),
              ],
              if (hasDue) ...<Widget>[
                const SizedBox(width: LingferTokens.space8),
                _buildStartReviewButton(palette),
              ],
            ],
          ],
        );

        return LingferSurfaceCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: singleRow || (!showBySource && !hasDue)
              ? headerRow
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    headerRow,
                    const SizedBox(height: 12),
                    if (stackButtons) ...[
                      if (hasDue) _buildStartReviewButton(palette),
                      if (hasDue && showBySource) const SizedBox(height: 8),
                      if (showBySource) _buildBySourceButton(palette),
                    ] else
                      Row(
                        children: <Widget>[
                          if (showBySource)
                            Expanded(
                              flex: bySource.ceil(),
                              child: _buildBySourceButton(palette),
                            ),
                          if (showBySource && hasDue) const SizedBox(width: 10),
                          if (hasDue)
                            Expanded(
                              flex: start.ceil(),
                              child: _buildStartReviewButton(palette),
                            ),
                        ],
                      ),
                  ],
                ),
        );
      },
    );
  }
}
