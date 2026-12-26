import 'package:flutter/widgets.dart';

import '../../app/strings.dart';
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
        textScaler: TextScaler.noScaling,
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

/// A single focus stop. The decorative badge may read 99+ visually, while
/// VoiceOver and TalkBack receive the full number and the selected state.
class _TabAction extends StatelessWidget {
  const _TabAction({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.badgeCount,
    required this.child,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badgeCount;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      container: true,
      selected: selected,
      excludeSemantics: true,
      inMutuallyExclusiveGroup: true,
      onTap: onTap,
      label: badgeCount > 0
          ? '$label，${LingferStrings.dueReviewBadge(badgeCount)}'
          : label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: child,
      ),
    );
  }
}

class _TabLabel extends StatelessWidget {
  const _TabLabel(this.label, this.selected, this.fg, this.size);
  final String label;
  final bool selected;
  final Color fg;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Flexible(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
              color: fg,
              fontSize: size,
              height: 1.2,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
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
      child: _TabAction(
        label: label,
        selected: selected,
        badgeCount: badgeCount,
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
              _TabLabel(label, selected, fg, LingferTokens.fontSizeGloss),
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

    final body = _TabAction(
      label: label,
      selected: selected,
      badgeCount: badgeCount,
      onTap: onTap,
      child: Column(
        children: <Widget>[
          SizedBox(height: expandRow ? 11 : 10),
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
          _TabLabel(label, selected, fg, 12),
          const SizedBox(height: 3),
        ],
      ),
    );

    return expandRow ? Expanded(child: body) : body;
  }
}
