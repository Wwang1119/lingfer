import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';

/// Adaptive due-review summary card (`P4 · 双端与折叠屏外屏对齐`):
/// - Keeps icon + `今天待复习 X 个` + `[按来源] [开始复习]` on one horizontal row
///   whenever there is ample room (standard iPhone / Android phone / Fold inner);
/// - Automatically drops the action buttons onto a balanced second row on narrow
///   Fold outer cover screens (`~309dp`) or enlarged system font sizes so the
///   heading `今天待复习 X 个` NEVER wraps into a vertical single-character column.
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

  bool _fitsSingleRow({
    required BuildContext context,
    required double maxWidth,
    required String titleText,
    required TextStyle titleStyle,
    required bool showBySource,
    required bool showStart,
  }) {
    if (!showBySource && !showStart) return true;
    final scaler = MediaQuery.textScalerOf(context);
    final titleTp = TextPainter(
      text: TextSpan(text: titleText, style: titleStyle),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    )..layout();

    const btnStyle = TextStyle(
      fontSize: LingferTokens.fontSizeCaption + 0.5,
      fontWeight: FontWeight.w600,
    );
    double buttonsW = 0;
    if (showBySource) {
      final tp = TextPainter(
        text: const TextSpan(
          text: LingferStrings.reviewBySourceAction,
          style: btnStyle,
        ),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      buttonsW += LingferTokens.space8 + tp.width + 24;
    }
    if (showStart) {
      final tp = TextPainter(
        text: const TextSpan(
          text: LingferStrings.startReview,
          style: btnStyle,
        ),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      buttonsW += LingferTokens.space8 + tp.width + 28;
    }

    final requiredW = 32.0 + 38.0 + 12.0 + titleTp.width + 12.0 + buttonsW;
    return requiredW <= maxWidth;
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
        constraints: const BoxConstraints(minHeight: 38),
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
        constraints: const BoxConstraints(minHeight: 38),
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
    final iconBg =
        hasDue ? LingferTokens.amberTint : LingferTokens.successTint;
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
        final singleRow = _fitsSingleRow(
          context: context,
          maxWidth:
              constraints.maxWidth.isFinite ? constraints.maxWidth : 360.0,
          titleText: titleText,
          titleStyle: titleStyle,
          showBySource: showBySource,
          showStart: hasDue,
        );

        final headerRow = Row(
          children: <Widget>[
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
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    titleText,
                    key: const Key('vocab_due_review_header_title'),
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: titleStyle,
                  ),
                  if (!hasDue) ...<Widget>[
                    const SizedBox(height: 2.5),
                    Text(
                      LingferStrings.noReviewDueSubtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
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
          child: singleRow
              ? headerRow
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    headerRow,
                    const SizedBox(height: 12),
                    Row(
                      children: <Widget>[
                        if (showBySource)
                          Expanded(
                            flex: hasDue ? 2 : 1,
                            child: _buildBySourceButton(palette),
                          ),
                        if (showBySource && hasDue)
                          const SizedBox(width: 10),
                        if (hasDue)
                          Expanded(
                            flex: 3,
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
