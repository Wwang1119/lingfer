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

  static const _buttonStyle = TextStyle(
    fontSize: LingferTokens.fontSizeCaption + .5,
    fontWeight: FontWeight.w600,
  );

  Widget _action(LingferPalette palette, {required bool start}) {
    final callback = start ? onStartReview : onReviewBySource;
    return CupertinoButton(
      key: Key(
        start ? 'vocab_start_review_button' : 'vocab_review_by_source_button',
      ),
      padding: EdgeInsets.zero,
      minimumSize: const Size(48, 48),
      onPressed: callback == null
          ? null
          : () {
              if (start) {
                HapticFeedback.lightImpact();
              } else {
                HapticFeedback.selectionClick();
              }
              callback();
            },
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(
          horizontal: LingferTokens.space12,
          vertical: LingferTokens.space8,
        ),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: start ? palette.brand : palette.background,
          borderRadius: BorderRadius.circular(LingferTokens.space12),
          border: start ? null : Border.all(color: palette.divider),
        ),
        child: Text(
          start
              ? LingferStrings.startReview
              : LingferStrings.reviewBySourceAction,
          textAlign: TextAlign.center,
          style: _buttonStyle.copyWith(
            color: start ? palette.onBrand : palette.brand,
          ),
        ),
      ),
    );
  }

  TextStyle _titleStyle(LingferPalette palette) => TextStyle(
    color: palette.ink,
    fontSize: LingferTokens.fontSizeBody - .5,
    fontWeight: FontWeight.w600,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
  Widget _heading(
    LingferPalette palette,
    bool canShowIcon,
    List<Widget> actions,
  ) {
    final isDark = palette.brightness == Brightness.dark;
    final hasDue = dueCount > 0;
    final iconBg = hasDue ? LingferTokens.amberTint : LingferTokens.successTint;
    final iconColor = hasDue ? palette.revisit : palette.success;
    final titleText = LingferStrings.dueReviewHeader(dueCount);

    return Row(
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
              hasDue ? CupertinoIcons.sparkles : CupertinoIcons.checkmark_seal,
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
                style: _titleStyle(palette),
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

        for (final button in actions) ...[
          const SizedBox(width: LingferTokens.space8),
          button,
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final hasDue = dueCount > 0;
    final showBySource = onReviewBySource != null;
    final title = LingferStrings.dueReviewHeader(dueCount);
    final actions = [
      if (showBySource) _action(palette, start: false),
      if (hasDue) _action(palette, start: true),
    ];
    return LingferSurfaceCard(
      padding: const EdgeInsets.symmetric(
        horizontal: LingferTokens.space16,
        vertical: LingferTokens.space12,
      ),
      child: LayoutBuilder(
        builder: (context, bounds) {
          final width = bounds.maxWidth;
          final text = _widthOf(context, title, _titleStyle(palette));
          double measure(String label) =>
              _widthOf(context, label, _buttonStyle) + 32;
          final source = showBySource
              ? measure(LingferStrings.reviewBySourceAction)
              : 0;
          final start = hasDue ? measure(LingferStrings.startReview) : 0;
          final canShowIcon = width >= text + 52;
          if (actions.isEmpty || width >= text + 52 + source + start + 24) {
            return _heading(palette, canShowIcon, actions);
          }
          final stack = source + start + 12 > width;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _heading(palette, canShowIcon, const []),
              const SizedBox(height: LingferTokens.space12),
              if (stack || actions.length == 1) ...[
                actions.last,
                if (actions.length == 2) ...[
                  const SizedBox(height: LingferTokens.space8),
                  actions.first,
                ],
              ] else
                Row(
                  children: [
                    Expanded(flex: source.ceil(), child: actions.first),
                    const SizedBox(width: LingferTokens.space8),
                    Expanded(flex: start.ceil(), child: actions.last),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}
