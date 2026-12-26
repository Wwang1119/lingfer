import 'package:flutter/cupertino.dart';

import '../../../app/strings.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/ai/ai_client.dart';
import '../../../shared/widgets/editorial_segmented_bar.dart';

class ComprehensionSheetHeader extends StatelessWidget {
  const ComprehensionSheetHeader({
    required this.isGuideTab,
    required this.isAcademicStyle,
    required this.palette,
    required this.onTabChanged,
    required this.onSwitchStyleLink,
    super.key,
  });

  final bool isGuideTab;
  final bool isAcademicStyle;
  final LingferPalette palette;
  final ValueChanged<bool> onTabChanged;
  final VoidCallback onSwitchStyleLink;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        LingferTokens.space16,
        LingferTokens.space12,
        LingferTokens.space16,
        LingferTokens.space8,
      ),
      child: Column(
        children: <Widget>[
          Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: palette.divider,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: LingferTokens.space12),
          LayoutBuilder(
            builder: (context, constraints) {
              return _controls(context, constraints);
            },
          ),
        ],
      ),
    );
  }

  Widget _controls(BuildContext context, BoxConstraints constraints) {
    final tabs = LingferEditorialSegmentedBar<bool>(
      value: isGuideTab,
      height: 48,
      onChanged: onTabChanged,
      items: const [
        EditorialSegmentItem(
          value: false,
          label: LingferStrings.passageTranslationTab,
        ),
        EditorialSegmentItem(value: true, label: LingferStrings.aiPassageGuide),
      ],
    );
    final close = CupertinoButton(
      minimumSize: const Size.square(48),
      padding: EdgeInsets.zero,
      onPressed: () => Navigator.maybePop(context),
      child: Icon(
        CupertinoIcons.xmark,
        size: 19,
        color: palette.inkSecondary,
        semanticLabel: LingferStrings.close,
      ),
    );
    final change = CupertinoButton(
      minimumSize: const Size.square(48),
      padding: EdgeInsets.zero,
      onPressed: onSwitchStyleLink,
      child: Text(
        isAcademicStyle
            ? LingferStrings.switchToNovelLens
            : LingferStrings.switchToPaperLens,
        style: TextStyle(
          color: palette.inkSecondary,
          fontSize: LingferTokens.fontSizeCaption + 1,
        ),
      ),
    );
    if (constraints.maxWidth <
        MediaQuery.textScalerOf(context).scale(242) + 52) {
      return Column(
        children: [
          Row(
            children: [
              Expanded(child: tabs),
              close,
            ],
          ),
          Align(alignment: Alignment.centerRight, child: change),
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: tabs),
        const SizedBox(width: LingferTokens.space12),
        change,
        close,
      ],
    );
  }
}

class GuideSectionCard extends StatelessWidget {
  const GuideSectionCard({
    required this.label,
    required this.body,
    required this.palette,
    super.key,
  });

  final String label;
  final String body;
  final LingferPalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(LingferTokens.space16),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(LingferTokens.cardRadius),
        border: Border.all(color: palette.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: TextStyle(
              color: palette.inkSecondary,
              fontSize: LingferTokens.fontSizeCaption,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: LingferTokens.space8),
          Text(
            body,
            style: TextStyle(
              color: palette.ink,
              fontSize: LingferTokens.fontSizeBody,
              height: 1.55,
            ),
          ),
        ],
      ),
    );
  }
}

class GuideKeyPointsCard extends StatelessWidget {
  const GuideKeyPointsCard({
    required this.points,
    required this.palette,
    super.key,
  });

  final List<PassageKeyPoint> points;
  final LingferPalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(LingferTokens.space16),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(LingferTokens.cardRadius),
        border: Border.all(color: palette.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            LingferStrings.guideSectionKeyPoints,
            style: TextStyle(
              color: palette.inkSecondary,
              fontSize: LingferTokens.fontSizeCaption,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: LingferTokens.space8),
          for (var i = 0; i < points.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(height: LingferTokens.space12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: palette.brand.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                points[i].span,
                style: TextStyle(
                  color: palette.brand,
                  fontFamily: LingferTokens.bodySerifFamily,
                  fontSize: LingferTokens.fontSizeCaption + 1,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              points[i].explanation,
              style: TextStyle(
                color: palette.ink,
                fontSize: LingferTokens.fontSizeBody - 1,
                height: 1.5,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class ComprehensionSkeleton extends StatelessWidget {
  const ComprehensionSkeleton({required this.palette, super.key});

  final LingferPalette palette;

  @override
  Widget build(BuildContext context) {
    final barColor = palette.divider.withValues(alpha: 0.55);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: LingferTokens.space8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          for (final wFactor in <double>[0.92, 0.84, 0.66]) ...<Widget>[
            FractionallySizedBox(
              widthFactor: wFactor,
              child: Container(
                height: 14,
                decoration: BoxDecoration(
                  color: barColor,
                  borderRadius: BorderRadius.circular(7),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

class GuideResultBody extends StatelessWidget {
  const GuideResultBody({
    required this.result,
    required this.roleTitle,
    required this.palette,
    super.key,
  });

  final PassageExplainResult result;
  final String roleTitle;
  final LingferPalette palette;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (result.coreMeaning.isNotEmpty)
          GuideSectionCard(
            label: LingferStrings.guideSectionCore,
            body: result.coreMeaning,
            palette: palette,
          ),
        if (result.roleInContext.isNotEmpty) ...<Widget>[
          if (result.coreMeaning.isNotEmpty)
            const SizedBox(height: LingferTokens.space12),
          GuideSectionCard(
            label: roleTitle,
            body: result.roleInContext,
            palette: palette,
          ),
        ],
        if (result.keyPoints.isNotEmpty) ...<Widget>[
          const SizedBox(height: LingferTokens.space12),
          GuideKeyPointsCard(points: result.keyPoints, palette: palette),
        ],
      ],
    );
  }
}

class ComprehensionErrorRetryBlock extends StatelessWidget {
  const ComprehensionErrorRetryBlock({
    required this.message,
    required this.palette,
    required this.onRetry,
    this.actionLabel = LingferStrings.retry,
    super.key,
  });

  final String message;
  final LingferPalette palette;
  final VoidCallback? onRetry;
  final String actionLabel;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: LingferTokens.space16),
      child: Column(
        children: <Widget>[
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: palette.inkSecondary,
              fontSize: LingferTokens.fontSizeCaption + 1,
            ),
          ),
          const SizedBox(height: LingferTokens.space12),
          if (onRetry != null)
            CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              onPressed: onRetry,
              child: Text(actionLabel),
            ),
        ],
      ),
    );
  }
}
