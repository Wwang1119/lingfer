import 'package:flutter/widgets.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';

/// Shared tabular review-due pill badge with knock-out border (`P2`).
class NavReviewBadgePill extends StatelessWidget {
  const NavReviewBadgePill({required this.count, super.key});

  final int count;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4.5, vertical: 1.2),
      decoration: BoxDecoration(
        color: palette.revisit,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: palette.surface, width: 1.2),
      ),
      child: Text(
        count > 99 ? '99+' : '$count',
        style: const TextStyle(
          color: LingferTokens.coverInk,
          fontSize: 9,
          fontWeight: FontWeight.w700,
          height: 1.1,
          fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// Tab destination inside [FloatingCapsuleNavBar] (`P2`).
class CapsuleTabDestination extends StatelessWidget {
  const CapsuleTabDestination({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badgeCount = 0,
    super.key,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final fg = selected ? palette.brand : palette.inkSecondary;

    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: LingferTokens.primaryButtonHeight,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              AnimatedScale(
                scale: selected ? 1.06 : 1.0,
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    Icon(selected ? activeIcon : icon, size: 19.5, color: fg),
                    if (badgeCount > 0)
                      Positioned(
                        right: -10,
                        top: -4,
                        child: NavReviewBadgePill(count: badgeCount),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 2.5),
              Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  color: fg,
                  fontSize: LingferTokens.fontSizeGloss,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  letterSpacing: 0.25,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tab destination inside [AndroidM3BottomNavBar] and [AndroidM3NavRail] (`P2`).
class M3NavDestination extends StatelessWidget {
  const M3NavDestination({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badgeCount = 0,
    this.expandRow = true,
    super.key,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badgeCount;
  final bool expandRow;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final fg = selected ? palette.brand : palette.inkSecondary;

    final body = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          SizedBox(
            height: 32,
            child: Center(
              child: Stack(
                clipBehavior: Clip.none,
                children: <Widget>[
                  Icon(selected ? activeIcon : icon, size: 21, color: fg),
                  if (badgeCount > 0)
                    Positioned(
                      right: -11,
                      top: -4,
                      child: NavReviewBadgePill(count: badgeCount),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: 12,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );

    return expandRow ? Expanded(child: body) : body;
  }
}
