import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../app/strings.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import 'nav_tab_destination.dart';

const MethodChannel _kIosAccessibilityChannel =
    MethodChannel('lingfer/ios_accessibility');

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
    with SingleTickerProviderStateMixin {
  late final AnimationController _pillCtrl;
  double _pillPosition = 0.0;
  double _animFrom = 0.0;
  double _animTo = 0.0;
  bool _isDragging = false;
  int _lastDragReportedIndex = 0;

  bool _degradeBlur = false;
  bool _iosReduceTransparency = false;
  int _slowFrameStreak = 0;
  int _severeRasterThresholdUs = 32000;

  @override
  void initState() {
    super.initState();
    final initial = widget.currentIndex.clamp(0, 2).toDouble();
    _pillPosition = initial;
    _animFrom = initial;
    _animTo = initial;
    _lastDragReportedIndex = widget.currentIndex.clamp(0, 2);

    _pillCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    )..addListener(() {
        final t = Curves.easeOutCubic.transform(_pillCtrl.value);
        setState(() {
          _pillPosition = lerpDouble(_animFrom, _animTo, t) ?? _animTo;
        });
      });

    SchedulerBinding.instance.addTimingsCallback(_onFrameTimings);
    _syncIosReduceTransparency();
  }

  Future<void> _syncIosReduceTransparency() async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return;
    try {
      final res = await _kIosAccessibilityChannel
          .invokeMethod<bool>('isReduceTransparencyEnabled');
      if (mounted && res != null && res != _iosReduceTransparency) {
        setState(() => _iosReduceTransparency = res);
      }
    } catch (_) {
      // Headless widget tests have no native UIKit host.
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final displays = View.maybeOf(context)?.platformDispatcher.displays;
    final hz = (displays != null && displays.isNotEmpty)
        ? displays.first.refreshRate
        : 60.0;
    final safeHz = hz > 24.0 ? hz : 60.0;
    final frameBudgetUs = (1000000.0 / safeHz).round();
    _severeRasterThresholdUs = (frameBudgetUs * 2.2).round().clamp(18000, 38000);
  }

  @override
  void didUpdateWidget(covariant FloatingCapsuleNavBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextSlot = widget.currentIndex.clamp(0, 2);
    if (!_isDragging &&
        (oldWidget.currentIndex != widget.currentIndex ||
            (_animTo - nextSlot).abs() > 0.001)) {
      _animatePillTo(
        nextSlot.toDouble(),
        reduceMotion: MediaQuery.disableAnimationsOf(context),
      );
    }
  }

  void _animatePillTo(double targetSlot, {required bool reduceMotion}) {
    _animFrom = _pillPosition;
    _animTo = targetSlot.clamp(0.0, 2.0);
    if ((_animFrom - _animTo).abs() < 0.002) {
      setState(() => _pillPosition = _animTo);
      return;
    }
    if (reduceMotion) {
      _pillCtrl.stop();
      setState(() => _pillPosition = _animTo);
      return;
    }
    _pillCtrl
      ..duration = const Duration(milliseconds: 230)
      ..forward(from: 0.0);
  }

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(_onFrameTimings);
    _pillCtrl.dispose();
    super.dispose();
  }

  void _onFrameTimings(List<FrameTiming> timings) {
    if (_degradeBlur || !mounted) return;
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
        LingferThemeKind.light => solidFallback
            ? LingferTokens.navSurfaceLightFallback
            : LingferTokens.navSurfaceLight,
        LingferThemeKind.sepia => solidFallback
            ? LingferTokens.navSurfaceSepiaFallback
            : LingferTokens.navSurfaceSepia,
        LingferThemeKind.dark => solidFallback
            ? LingferTokens.navSurfaceDarkFallback
            : LingferTokens.navSurfaceDark,
      };

  Color _activePillFill(LingferPalette palette) => switch (palette.kind) {
        LingferThemeKind.light => const Color(0xF2FFFFFF),
        LingferThemeKind.sepia => const Color(0xF5FFFDF7),
        LingferThemeKind.dark => const Color(0x338FA8C8),
      };

  void _handleTap(int index) {
    final clamped = index.clamp(0, 2);
    HapticFeedback.selectionClick();
    widget.onTap(clamped);
    _animatePillTo(
      clamped.toDouble(),
      reduceMotion: MediaQuery.disableAnimationsOf(context),
    );
  }

  void _handleDragStart(DragStartDetails details) {
    _isDragging = true;
    _lastDragReportedIndex = widget.currentIndex.clamp(0, 2);
    _pillCtrl.stop();
  }

  void _handleDragUpdate(DragUpdateDetails details, double slotWidth) {
    const inset = 5.0;
    final rawSlot = ((details.localPosition.dx - inset) / slotWidth) - 0.5;
    final clampedPos = rawSlot.clamp(0.0, 2.0);
    setState(() => _pillPosition = clampedPos);
    final nearest = clampedPos.round().clamp(0, 2);
    if (nearest != _lastDragReportedIndex) {
      _lastDragReportedIndex = nearest;
      HapticFeedback.selectionClick();
      widget.onTap(nearest);
    }
  }

  void _handleDragEnd() {
    if (!_isDragging) return;
    _isDragging = false;
    final target = widget.currentIndex.clamp(0, 2).toDouble();
    _animatePillTo(
      target,
      reduceMotion: MediaQuery.disableAnimationsOf(context),
    );
  }

  Widget _buildPillBody({
    required LingferPalette palette,
    required bool isDark,
    required bool solidFallback,
    required double barWidth,
    required double slotWidth,
    required int activeIdx,
  }) {
    const inset = 5.0;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: _handleDragStart,
      onHorizontalDragUpdate: (d) => _handleDragUpdate(d, slotWidth),
      onHorizontalDragEnd: (_) => _handleDragEnd(),
      onHorizontalDragCancel: _handleDragEnd,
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
            Positioned(
              key: const Key('floating_nav_sliding_indicator'),
              left: inset + _pillPosition * slotWidth,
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
                  CapsuleTabDestination(
                    icon: CupertinoIcons.book,
                    activeIcon: CupertinoIcons.book_fill,
                    label: LingferStrings.tabLibrary,
                    selected: activeIdx == 0,
                    onTap: () => _handleTap(0),
                  ),
                  CapsuleTabDestination(
                    icon: CupertinoIcons.bookmark,
                    activeIcon: CupertinoIcons.bookmark_fill,
                    label: LingferStrings.tabVocab,
                    selected: activeIdx == 1,
                    badgeCount: widget.vocabBadgeCount,
                    onTap: () => _handleTap(1),
                  ),
                  CapsuleTabDestination(
                    icon: CupertinoIcons.slider_horizontal_3,
                    activeIcon: CupertinoIcons.slider_horizontal_3,
                    label: LingferStrings.tabSettings,
                    selected: activeIdx == 2,
                    onTap: () => _handleTap(2),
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
    final highContrast = MediaQuery.highContrastOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    final solidFallback = widget.forceSolidFallback ||
        _degradeBlur ||
        _iosReduceTransparency ||
        highContrast;
    final maxWidth = screenW >= 560
        ? LingferTokens.floatingNavMaxWidthInner
        : LingferTokens.floatingNavMaxWidthOuter;
    final barWidth =
        (screenW - LingferTokens.space48Clamp).clamp(240.0, maxWidth);
    final pillBody = _buildPillBody(
      palette: palette,
      isDark: isDark,
      solidFallback: solidFallback,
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
