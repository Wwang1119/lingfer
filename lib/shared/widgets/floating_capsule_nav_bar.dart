import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../app/strings.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';

/// Floating Apple-style capsule bottom navigation bar (`Phase E` + `P2` continuous
/// pill indicator).
///
/// Features:
/// - Continuous, interruptible sliding selection pill (no jump/fade gap when
///   switching `书架 <-> 生词 <-> 设置`);
/// - Horizontal thumb drag-to-scrub with Taptic Engine ticks;
/// - Frosted `BackdropFilter` glass with automatic raster-budget fallback and
///   high-contrast / reduced-motion adaptation.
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

  Color _surfaceColor(LingferPalette palette, bool solidFallback) {
    switch (palette.kind) {
      case LingferThemeKind.light:
        return solidFallback
            ? LingferTokens.navSurfaceLightFallback
            : LingferTokens.navSurfaceLight;
      case LingferThemeKind.sepia:
        return solidFallback
            ? LingferTokens.navSurfaceSepiaFallback
            : LingferTokens.navSurfaceSepia;
      case LingferThemeKind.dark:
        return solidFallback
            ? LingferTokens.navSurfaceDarkFallback
            : LingferTokens.navSurfaceDark;
    }
  }

  Color _activePillFill(LingferPalette palette) => switch (palette.kind) {
        LingferThemeKind.light => const Color(0xF2FFFFFF),
        LingferThemeKind.sepia => const Color(0xF5FFFDF7),
        LingferThemeKind.dark => const Color(0x338FA8C8),
      };

  void _triggerSelect(int index, {bool fromDrag = false}) {
    final clamped = index.clamp(0, 2);
    if (fromDrag && clamped == widget.currentIndex) return;
    HapticFeedback.selectionClick();
    widget.onTap(clamped);
  }

  Widget _buildPillBody({
    required LingferPalette palette,
    required bool isDark,
    required bool solidFallback,
    required bool reduceMotion,
    required double barWidth,
    required double slotWidth,
    required int activeIdx,
  }) {
    const inset = 5.0;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragUpdate: (details) {
        final relX = details.localPosition.dx - inset;
        _triggerSelect((relX ~/ slotWidth).clamp(0, 2), fromDrag: true);
      },
      child: Container(
        width: barWidth,
        height: LingferTokens.floatingNavHeight,
        decoration: BoxDecoration(
          color: _surfaceColor(palette, solidFallback),
          borderRadius: BorderRadius.circular(LingferTokens.floatingNavRadius),
          border: Border.all(
            color: isDark ? const Color(0x1FFFFFFF) : const Color(0x14162841),
            width: 0.85,
          ),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: isDark
                  ? LingferTokens.navShadowDark
                  : LingferTokens.navShadowLight,
              blurRadius: 30,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: Stack(
          children: <Widget>[
            AnimatedPositioned(
              key: const Key('floating_nav_sliding_indicator'),
              duration: reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              left: inset + activeIdx * slotWidth,
              top: inset,
              bottom: inset,
              width: slotWidth,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: _activePillFill(palette),
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(
                    color: isDark
                        ? const Color(0x24FFFFFF)
                        : const Color(0x14162841),
                    width: 0.75,
                  ),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: isDark
                          ? const Color(0x42000000)
                          : const Color(0x14162841),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(inset),
              child: Row(
                children: <Widget>[
                  _CapsuleTabItem(
                    icon: CupertinoIcons.book,
                    activeIcon: CupertinoIcons.book_fill,
                    label: LingferStrings.tabLibrary,
                    selected: activeIdx == 0,
                    onTap: () => _triggerSelect(0),
                  ),
                  _CapsuleTabItem(
                    icon: CupertinoIcons.bookmark,
                    activeIcon: CupertinoIcons.bookmark_fill,
                    label: LingferStrings.tabVocab,
                    selected: activeIdx == 1,
                    badgeCount: widget.vocabBadgeCount,
                    onTap: () => _triggerSelect(1),
                  ),
                  _CapsuleTabItem(
                    icon: CupertinoIcons.slider_horizontal_3,
                    activeIcon: CupertinoIcons.slider_horizontal_3,
                    label: LingferStrings.tabSettings,
                    selected: activeIdx == 2,
                    onTap: () => _triggerSelect(2),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final isDark = palette.brightness == Brightness.dark;
    final screenW = MediaQuery.sizeOf(context).width;
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final highContrast = MediaQuery.highContrastOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    final solidFallback = _degradeBlur || highContrast;
    final maxWidth = screenW >= 560
        ? LingferTokens.floatingNavMaxWidthInner
        : LingferTokens.floatingNavMaxWidthOuter;
    final barWidth =
        (screenW - LingferTokens.space48Clamp).clamp(240.0, maxWidth);
    final pillBody = _buildPillBody(
      palette: palette,
      isDark: isDark,
      solidFallback: solidFallback,
      reduceMotion: reduceMotion,
      barWidth: barWidth,
      slotWidth: (barWidth - 10.0) / 3.0,
      activeIdx: widget.currentIndex.clamp(0, 2),
    );

    return Padding(
      padding: EdgeInsets.only(bottom: safeBottom + LingferTokens.space12),
      child: Center(
        heightFactor: 1.0,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(LingferTokens.floatingNavRadius),
          child: solidFallback
              ? pillBody
              : BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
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
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    Icon(selected ? activeIcon : icon, size: 19.5, color: fg),
                    if (badgeCount > 0)
                      Positioned(
                        right: -10,
                        top: -4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4.5,
                            vertical: 1.2,
                          ),
                          decoration: BoxDecoration(
                            color: palette.revisit,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: palette.surface,
                              width: 1.2,
                            ),
                          ),
                          child: Text(
                            badgeCount > 99 ? '99+' : '$badgeCount',
                            style: const TextStyle(
                              color: LingferTokens.coverInk,
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              height: 1.1,
                              fontFeatures: <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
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
