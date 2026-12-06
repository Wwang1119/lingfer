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
    final fg = isDestructive ? palette.danger : palette.ink;
    final enabled = onPressed != null;

    return AnimatedOpacity(
      duration: LingferTokens.animationDuration,
      curve: LingferTokens.animationCurve,
      opacity: enabled ? 1.0 : 0.45,
      child: GestureDetector(
        onTap: onPressed,
        behavior: HitTestBehavior.opaque,
        child: Container(
          constraints: const BoxConstraints(
            minHeight: LingferTokens.primaryButtonHeight,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: LingferTokens.space16,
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
                Icon(icon, size: LingferTokens.fontSizeBody, color: fg),
                const SizedBox(width: LingferTokens.space8),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: fg,
                    fontSize: LingferTokens.fontSizeBody,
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
