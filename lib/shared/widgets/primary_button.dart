import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';

/// Primary brand action button built exclusively on [LingferTokens].
class LingferPrimaryButton extends StatelessWidget {
  const LingferPrimaryButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
    this.expand = true,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool isLoading;
  final bool expand;

  Widget _content(LingferPalette palette, double fontSize, bool isCompact) {
    return Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        if (isLoading) ...<Widget>[
          CupertinoActivityIndicator(color: palette.onBrand),
          const SizedBox(width: LingferTokens.space8),
        ] else if (icon != null) ...<Widget>[
          Icon(icon, size: fontSize, color: palette.onBrand),
          SizedBox(width: isCompact ? 6 : LingferTokens.space8),
        ],
        Flexible(
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: palette.onBrand,
              fontSize: fontSize,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final isCompact =
        MediaQuery.sizeOf(context).width <
        LingferTokens.compactOuterWidthBreakpoint;
    final fontSize = isCompact
        ? LingferTokens.fontSizeBody - 1.5
        : LingferTokens.fontSizeBody;
    final enabled = onPressed != null && !isLoading;
    final content = _content(palette, fontSize, isCompact);

    return AnimatedOpacity(
      duration: LingferTokens.animationDuration,
      curve: LingferTokens.animationCurve,
      opacity: enabled ? 1.0 : 0.5,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(LingferTokens.cardRadius),
          boxShadow: enabled && palette.brightness == Brightness.light
              ? const <BoxShadow>[
                  BoxShadow(
                    color: LingferTokens.buttonShadowLight,
                    blurRadius: 18,
                    offset: Offset(0, 6),
                  ),
                ]
              : const <BoxShadow>[],
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: LingferTokens.primaryButtonHeight,
          ),
          child: CupertinoButton(
            padding: EdgeInsets.symmetric(
              horizontal: isCompact
                  ? LingferTokens.space12
                  : LingferTokens.space16,
              vertical: LingferTokens.space12,
            ),
            minimumSize: const Size(
              LingferTokens.minTouchTarget,
              LingferTokens.primaryButtonHeight,
            ),
            color: palette.brand,
            disabledColor: palette.brand,
            borderRadius: BorderRadius.circular(LingferTokens.cardRadius),
            onPressed: enabled
                ? () {
                    HapticFeedback.lightImpact();
                    onPressed!();
                  }
                : null,
            child: content,
          ),
        ),
      ),
    );
  }
}
