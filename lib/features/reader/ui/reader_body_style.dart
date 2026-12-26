import 'package:flutter/widgets.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';

/// Both the page fitter and the interactive text use exactly this style.
TextStyle readerBodyStyle(
  BuildContext context, {
  required double fontSize,
  required bool glossed,
  required double lineSpacingDelta,
}) {
  final base = glossed
      ? LingferTokens.readerLineHeightGlossed
      : LingferTokens.readerLineHeightPlain;
  return DefaultTextStyle.of(context).style.copyWith(
    fontFamily: LingferTokens.bodySerifFamily,
    fontSize: fontSize,
    height: base + lineSpacingDelta,
    letterSpacing: 0,
    wordSpacing: 0,
    color: LingferAppTheme.paletteOf(context).ink,
    fontWeight: MediaQuery.boldTextOf(context) ? FontWeight.bold : null,
  );
}

/// Pagination reserves the same line box whether a gloss arrives immediately
/// or asynchronously. No reflow is triggered by a late dictionary load.
double readerGlossHeadroom(TextScaler scaler) =>
    (LingferTokens.fontSizeGloss * scaler.scale(1).clamp(.95, 1.2) + 6)
        .ceilToDouble();
