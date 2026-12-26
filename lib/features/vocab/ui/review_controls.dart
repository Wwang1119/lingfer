import 'package:flutter/cupertino.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../domain/review_timing.dart';

/// Actions are pinned only if they leave space to read the question.
class ReviewLayout extends StatelessWidget {
  const ReviewLayout({required this.prompt, required this.controls, super.key});
  final Widget prompt;
  final Widget controls;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    return LayoutBuilder(
      builder: (context, bounds) {
        final inline =
            bounds.maxHeight < 360 ||
            bounds.maxWidth < 260 ||
            (scale > 1.5 && bounds.maxHeight < 560) ||
            scale > 1.8;
        return inline
            ? SingleChildScrollView(
                primary: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [prompt, controls],
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: SingleChildScrollView(primary: false, child: prompt),
                  ),
                  controls,
                ],
              );
      },
    );
  }
}

class ReviewControls extends StatelessWidget {
  const ReviewControls({
    required this.revealed,
    required this.selfGrade,
    required this.correct,
    required this.retry,
    required this.busy,
    required this.onlyQuestion,
    required this.onShow,
    required this.onGrade,
    required this.timing,
    super.key,
  });
  final bool revealed, selfGrade, correct, retry, busy, onlyQuestion;
  final VoidCallback onShow;
  final void Function(bool correct, bool mastered) onGrade;
  final ReviewTiming timing;

  String get _schedule {
    if (retry) return LingferVocabStrings.reviewPractice;
    if (timing.isEarly) return LingferVocabStrings.reviewEarly;
    if (timing.graduates) return LingferVocabStrings.reviewGraduates;
    final days = timing.state.intervalDays;
    return days <= 1
        ? LingferStrings.nextReviewTomorrow
        : LingferStrings.nextReviewInDays(days);
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final again = onlyQuestion
        ? LingferVocabStrings.retryThisWord
        : LingferStrings.reviewRetryLater;
    const gap = SizedBox(height: LingferTokens.space8);
    return Padding(
      padding: const EdgeInsets.only(top: LingferTokens.space12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!revealed)
            LingferSecondaryButton(
              label: selfGrade
                  ? LingferVocabStrings.reviewSelfCheck
                  : LingferStrings.reviewRevealDirectly,
              onPressed: busy ? null : onShow,
            )
          else ...[
            if (!selfGrade || retry || timing.isEarly) ...[
              Text(
                _schedule,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: palette.inkSecondary,
                  fontSize: LingferTokens.fontSizeCaption,
                ),
              ),
              gap,
            ],
            LingferPrimaryButton(
              label: selfGrade
                  ? LingferVocabStrings.reviewRemember
                  : correct
                  ? LingferStrings.reviewNextItem
                  : again,
              onPressed: busy
                  ? null
                  : () => onGrade(selfGrade || correct, false),
            ),
            if (selfGrade || correct) ...[
              gap,
              LingferSecondaryButton(
                label: selfGrade
                    ? (onlyQuestion
                          ? LingferVocabStrings.retryThisWord
                          : LingferVocabStrings.reviewForgot)
                    : LingferStrings.reviewMarkMastered,
                onPressed: busy
                    ? null
                    : selfGrade
                    ? () => onGrade(false, false)
                    : () => onGrade(true, true),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
