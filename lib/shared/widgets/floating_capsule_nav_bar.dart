import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/scheduler.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import 'ios_reduce_transparency.dart';
import 'nav_destinations.dart';
import 'nav_indicator_track.dart';

/// Floating Apple-style capsule bottom navigation bar (`Phase E` + `P2` baseline):
/// - True continuous finger-tracking & mid-flight interruptible pill retargeting
///   (rapid `0 -> 2 -> 1` reversals reverse smoothly from exact in-flight X);
/// - Refresh-rate-aware raster budget (`120Hz` ProMotion vs `60Hz`) decoupled
///   from Android;
/// - Crisp solid fallback (`清晰实底`) under Reduce Transparency / High Contrast
///   and simplified transition (`减少动态效果`) under Reduce Motion.
class FloatingCapsuleNavBar extends StatefulWidget {
  const FloatingCapsuleNavBar({
    required this.currentIndex,
    required this.onTap,
    this.vocabBadgeCount = 0,
    this.forceSolidFallback = false,
    super.key,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;
  final int vocabBadgeCount;
  final bool forceSolidFallback;

  @override
  State<FloatingCapsuleNavBar> createState() => _FloatingCapsuleNavBarState();
}

class _FloatingCapsuleNavBarState extends State<FloatingCapsuleNavBar>
    with IosReduceTransparency {
  bool _degradeBlur = false;
  bool _visible = true;
  int _slowFrameStreak = 0;
  int _severeRasterThresholdUs = 32000;

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(_onFrameTimings);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible =
        TickerMode.valuesOf(context).enabled &&
        ModalRoute.of(context)?.isCurrent != false;
    final hz = View.of(context).display.refreshRate;
    final safeHz = hz.isFinite && hz > 24 ? hz : 60.0;
    final frameBudgetUs = (1000000.0 / safeHz).round();
    _severeRasterThresholdUs = (frameBudgetUs * 2.2).round().clamp(
      18000,
      38000,
    );
  }

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(_onFrameTimings);
    super.dispose();
  }

  void _onFrameTimings(List<FrameTiming> timings) {
    if (_degradeBlur || !mounted) return;
    if (!_visible) {
      _slowFrameStreak = 0;
      return;
    }
    for (final timing in timings) {
      if (timing.rasterDuration.inMicroseconds > _severeRasterThresholdUs) {
        _slowFrameStreak += 1;
        if (_slowFrameStreak >= 8 && mounted) {
          setState(() => _degradeBlur = true);
          return;
        }
      } else {
        _slowFrameStreak = 0;
      }
    }
  }

  Color _surfaceColor(LingferPalette palette, bool solidFallback) =>
      switch (palette.kind) {
        LingferThemeKind.light =>
          solidFallback
              ? LingferTokens.navSurfaceLightFallback.withAlpha(255)
              : LingferTokens.navSurfaceLight,
        LingferThemeKind.sepia =>
          solidFallback
              ? LingferTokens.navSurfaceSepiaFallback.withAlpha(255)
              : LingferTokens.navSurfaceSepia,
        LingferThemeKind.dark =>
          solidFallback
              ? LingferTokens.navSurfaceDarkFallback.withAlpha(255)
              : LingferTokens.navSurfaceDark,
      };

  Color _activePillFill(LingferPalette palette) => switch (palette.kind) {
    LingferThemeKind.light => const Color(0xF2FFFFFF),
    LingferThemeKind.sepia => const Color(0xF5FFFDF7),
    LingferThemeKind.dark => const Color(0x338FA8C8),
  };

  Widget _buildPillBody({
    required LingferPalette palette,
    required bool isDark,
    required bool solidFallback,
    required double barWidth,
    required double slotWidth,
    required int activeIdx,
  }) {
    const inset = 5.0;
    return Container(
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

      child: NavIndicatorTrack(
        index: activeIdx,
        onSelected: widget.onTap,
        slotWidth: slotWidth,
        inset: inset,
        indicator: (position) => Positioned(
          key: const Key('floating_nav_sliding_indicator'),
          left: inset + position * slotWidth,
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
        destinations: Padding(
          padding: const EdgeInsets.all(inset),
          child: NavDestinations(
            capsule: true,
            index: activeIdx,
            count: widget.vocabBadgeCount,
            onTap: widget.onTap,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final solidFallback =
        widget.forceSolidFallback ||
        _degradeBlur ||
        iosReduceTransparency ||
        MediaQuery.highContrastOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.only(bottom: LingferTokens.space12),
        child: LayoutBuilder(
          builder: (context, bounds) {
            final available = bounds.maxWidth.isFinite
                ? bounds.maxWidth
                : MediaQuery.sizeOf(context).width;
            if (available <= 10) return const SizedBox.shrink();
            final maximum = available >= 560
                ? LingferTokens.floatingNavMaxWidthInner
                : LingferTokens.floatingNavMaxWidthOuter;
            final width = (available - LingferTokens.space48Clamp)
                .clamp(240.0, maximum)
                .clamp(0.0, available);
            final pill = _buildPillBody(
              palette: palette,
              isDark: palette.brightness == Brightness.dark,
              solidFallback: solidFallback,
              barWidth: width,
              slotWidth: (width - 10) / 3,
              activeIdx: widget.currentIndex.clamp(0, 2),
            );
            return Center(
              heightFactor: 1,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(
                  LingferTokens.floatingNavRadius,
                ),
                child: solidFallback
                    ? pill
                    : BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                        child: pill,
                      ),
              ),
            );
          },
        ),
      ),
    );
  }
}
