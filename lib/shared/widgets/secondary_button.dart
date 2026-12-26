import 'package:flutter/cupertino.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';

/// Outlined secondary button built exclusively on [LingferTokens].
class LingferSecondaryButton extends StatelessWidget {
  const LingferSecondaryButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.expand = true,
    this.isDestructive = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool expand;
  final bool isDestructive;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final isCompact =
        MediaQuery.sizeOf(context).width <
        LingferTokens.compactOuterWidthBreakpoint;
    final fontSize = isCompact
        ? LingferTokens.fontSizeBody - 1.5
        : LingferTokens.fontSizeBody;
    final fg = isDestructive ? palette.danger : palette.ink;
    final enabled = onPressed != null;

    return AnimatedOpacity(
      duration: LingferTokens.animationDuration,
      curve: LingferTokens.animationCurve,
      opacity: enabled ? 1.0 : 0.45,
      child: CupertinoButton(
        onPressed: onPressed,
        minimumSize: const Size.square(LingferTokens.minTouchTarget),
        padding: EdgeInsets.zero,
        child: Container(
          constraints: const BoxConstraints(
            minHeight: LingferTokens.primaryButtonHeight,
          ),
          padding: EdgeInsets.symmetric(
            horizontal: isCompact
                ? LingferTokens.space12
                : LingferTokens.space16,
            vertical: LingferTokens.space12,
          ),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(LingferTokens.cardRadius),
            border: Border.all(
              color: palette.brightness == Brightness.dark
                  ? LingferTokens.darkSubtleBorder
                  : LingferTokens.lightSubtleBorder,
            ),
            boxShadow: palette.brightness == Brightness.light
                ? const <BoxShadow>[
                    BoxShadow(
                      color: LingferTokens.lightCardShadowAmbient,
                      blurRadius: 20,
                      offset: Offset(0, 6),
                    ),
                  ]
                : const <BoxShadow>[],
          ),
          child: Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              if (icon != null) ...<Widget>[
                Icon(icon, size: fontSize, color: fg),
                SizedBox(width: isCompact ? 6 : LingferTokens.space8),
              ],
              Flexible(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: fg,
                    fontSize: fontSize,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
