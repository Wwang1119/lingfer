import 'package:flutter/cupertino.dart';

import '../../app/strings.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';

/// Compact pill displaying an exam vocabulary level tag (e.g. CET-4, CET-6, GRE).
class LingferLevelBadge extends StatelessWidget {
  const LingferLevelBadge({
    required this.label,
    this.highlighted = false,
    super.key,
  });

  factory LingferLevelBadge.fromNumericLevel(
    int level, {
    bool highlighted = false,
    Key? key,
  }) {
    return LingferLevelBadge(
      key: key,
      label: labelForNumericLevel(level),
      highlighted: highlighted,
    );
  }

  final String label;
  final bool highlighted;

  static String labelForNumericLevel(int level) {
    switch (level) {
      case 1:
        return LingferStrings.levelZk;
      case 2:
        return LingferStrings.levelGk;
      case 3:
        return LingferStrings.levelCet4;
      case 4:
        return LingferStrings.levelCet6;
      case 5:
        return LingferStrings.levelKy;
      case 6:
        return LingferStrings.levelToefl;
      case 7:
        return LingferStrings.levelGre;
      default:
        return LingferStrings.levelAdvanced;
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final bg = highlighted ? palette.brand : palette.background;
    final fg = highlighted ? palette.onBrand : palette.gloss;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: LingferTokens.space8,
        vertical: LingferTokens.space4,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(LingferTokens.space8),
        border: Border.all(
          color: highlighted ? palette.brand : palette.divider,
        ),
      ),
      child: Text(
        label,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: fg,
          fontSize: LingferTokens.fontSizeCaption,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
