import 'package:flutter/cupertino.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';

/// Standard elevated/bordered card container using [LingferTokens.cardRadius].
class LingferSurfaceCard extends StatelessWidget {
  const LingferSurfaceCard({
    required this.child,
    this.padding = const EdgeInsets.all(LingferTokens.space16),
    this.onTap,
    this.onLongPress,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final card = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(LingferTokens.cardRadius),
        border: Border.all(color: palette.divider),
      ),
      child: child,
    );

    if (onTap == null && onLongPress == null) {
      return card;
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: onLongPress,
      child: card,
    );
  }
}
