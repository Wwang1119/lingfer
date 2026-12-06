import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/scheduler.dart';

import '../../app/strings.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';

/// Floating Apple-style capsule bottom navigation bar (`Phase E`).
/// Uses `BackdropFilter` frosted blur by default and automatically degrades
/// to high-opacity translucent fill + ambient shadow if consecutive raster
/// frames exceed budget on large/foldable displays (`Fold5` inner screen guard).
class FloatingCapsuleNavBar extends StatefulWidget {
  const FloatingCapsuleNavBar({
    required this.currentIndex,
    required this.onTap,
    this.vocabBadgeCount = 0,
    super.key,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;
  final int vocabBadgeCount;

  @override
  State<FloatingCapsuleNavBar> createState() => _FloatingCapsuleNavBarState();
}

class _FloatingCapsuleNavBarState extends State<FloatingCapsuleNavBar> {
  bool _degradeBlur = false;
  int _slowFrameStreak = 0;

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(_onFrameTimings);
  }

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(_onFrameTimings);
    super.dispose();
  }

  void _onFrameTimings(List<FrameTiming> timings) {
    if (_degradeBlur || !mounted) return;
    for (final timing in timings) {
      if (timing.rasterDuration.inMicroseconds > 16000) {
        _slowFrameStreak += 1;
        if (_slowFrameStreak >= 5 && mounted) {
          setState(() => _degradeBlur = true);
          return;
        }
      } else {
        _slowFrameStreak = 0;
      }
    }
  }

  Color _surfaceColor(LingferPalette palette) {
    switch (palette.kind) {
      case LingferThemeKind.light:
        return _degradeBlur
            ? LingferTokens.navSurfaceLightFallback
            : LingferTokens.navSurfaceLight;
      case LingferThemeKind.sepia:
        return _degradeBlur
            ? LingferTokens.navSurfaceSepiaFallback
            : LingferTokens.navSurfaceSepia;
      case LingferThemeKind.dark:
        return _degradeBlur
            ? LingferTokens.navSurfaceDarkFallback
            : LingferTokens.navSurfaceDark;
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final isDark = palette.brightness == Brightness.dark;
    final screenW = MediaQuery.sizeOf(context).width;
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final maxWidth = screenW >= 560
        ? LingferTokens.floatingNavMaxWidthInner
        : LingferTokens.floatingNavMaxWidthOuter;
    final barWidth = (screenW - LingferTokens.space48Clamp).clamp(240.0, maxWidth);

    final pillBody = Container(
      width: barWidth,
      height: LingferTokens.floatingNavHeight,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: _surfaceColor(palette),
        borderRadius: BorderRadius.circular(LingferTokens.floatingNavRadius),
        border: Border.all(
          color: isDark
              ? LingferTokens.darkSubtleBorder
              : LingferTokens.lightSubtleBorder,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: isDark
                ? LingferTokens.navShadowDark
                : LingferTokens.navShadowLight,
            blurRadius: 32,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Row(
        children: <Widget>[
          _CapsuleTabItem(
            icon: CupertinoIcons.book,
            activeIcon: CupertinoIcons.book_fill,
            label: LingferStrings.tabLibrary,
            selected: widget.currentIndex == 0,
            onTap: () => widget.onTap(0),
          ),
          _CapsuleTabItem(
            icon: CupertinoIcons.bookmark,
            activeIcon: CupertinoIcons.bookmark_fill,
            label: LingferStrings.tabVocab,
            selected: widget.currentIndex == 1,
            badgeCount: widget.vocabBadgeCount,
            onTap: () => widget.onTap(1),
          ),
          _CapsuleTabItem(
            icon: CupertinoIcons.slider_horizontal_3,
            activeIcon: CupertinoIcons.slider_horizontal_3,
            label: LingferStrings.tabSettings,
            selected: widget.currentIndex == 2,
            onTap: () => widget.onTap(2),
          ),
        ],
      ),
    );

    return Padding(
      padding: EdgeInsets.only(bottom: safeBottom + LingferTokens.space12),
      child: Center(
        heightFactor: 1.0,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(LingferTokens.floatingNavRadius),
          child: _degradeBlur
              ? pillBody
              : BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                  child: pillBody,
                ),
        ),
      ),
    );
  }
}

class _CapsuleTabItem extends StatelessWidget {
  const _CapsuleTabItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badgeCount = 0,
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
    final isDark = palette.brightness == Brightness.dark;
    final fg = selected ? palette.brand : palette.inkSecondary;

    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: LingferTokens.animationDuration,
          curve: LingferTokens.animationCurve,
          height: LingferTokens.primaryButtonHeight,
          decoration: BoxDecoration(
            color: selected
                ? (isDark
                    ? LingferTokens.brandPillDark
                    : LingferTokens.brandPillLight)
                : null,
            borderRadius: BorderRadius.circular(25),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Stack(
                clipBehavior: Clip.none,
                children: <Widget>[
                  Icon(
                    selected ? activeIcon : icon,
                    size: 19,
                    color: fg,
                  ),
                  if (badgeCount > 0)
                    Positioned(
                      right: -9,
                      top: -3,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: palette.revisit,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          badgeCount > 99 ? '99+' : '$badgeCount',
                          style: const TextStyle(
                            color: LingferTokens.coverInk,
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            height: 1.1,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  color: fg,
                  fontSize: LingferTokens.fontSizeGloss,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
