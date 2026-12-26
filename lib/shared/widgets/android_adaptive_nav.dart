import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../../app/strings.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import 'nav_tab_destination.dart';

/// Material 3 docked bottom navigation bar for Android phones & Fold outer
/// screens (`width < 600dp`, `P2 · Android 独立调校`).
///
/// Uses a stable tonal surface (no expensive `BackdropFilter` blur passes) and
/// a mid-flight interruptible M3 stadium indicator pill (`64×32dp`) that also
/// supports horizontal thumb-scrubbing.
class AndroidM3BottomNavBar extends StatefulWidget {
  const AndroidM3BottomNavBar({
    required this.currentIndex,
    required this.onTap,
    this.vocabBadgeCount = 0,
    super.key,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;
  final int vocabBadgeCount;

  @override
  State<AndroidM3BottomNavBar> createState() => _AndroidM3BottomNavBarState();
}

class _AndroidM3BottomNavBarState extends State<AndroidM3BottomNavBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  double _slotPos = 0.0;
  double _fromPos = 0.0;
  double _toPos = 0.0;
  bool _dragging = false;
  int _lastReported = 0;

  @override
  void initState() {
    super.initState();
    final init = widget.currentIndex.clamp(0, 2).toDouble();
    _slotPos = init;
    _fromPos = init;
    _toPos = init;
    _lastReported = widget.currentIndex.clamp(0, 2);
    _ctrl =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 220),
        )..addListener(() {
          final t = Curves.easeOutCubic.transform(_ctrl.value);
          setState(() => _slotPos = lerpDouble(_fromPos, _toPos, t) ?? _toPos);
        });
  }

  @override
  void didUpdateWidget(covariant AndroidM3BottomNavBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.currentIndex.clamp(0, 2);
    if (!_dragging &&
        (oldWidget.currentIndex != widget.currentIndex ||
            (_toPos - next).abs() > 0.001)) {
      _retarget(next.toDouble());
    }
  }

  void _retarget(double target) {
    _fromPos = _slotPos;
    _toPos = target.clamp(0.0, 2.0);
    if ((_fromPos - _toPos).abs() < 0.002 ||
        MediaQuery.disableAnimationsOf(context)) {
      _ctrl.stop();
      setState(() => _slotPos = _toPos);
      return;
    }
    _ctrl.forward(from: 0.0);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _selectTab(int idx) {
    final clamped = idx.clamp(0, 2);
    HapticFeedback.selectionClick();
    widget.onTap(clamped);
    _retarget(clamped.toDouble());
  }

  Color _m3Surface(LingferPalette palette, bool highContrast) {
    if (highContrast) return palette.surface;
    return switch (palette.kind) {
      LingferThemeKind.light => const Color(0xF8FFFFFF),
      LingferThemeKind.sepia => const Color(0xF8FCF6E8),
      LingferThemeKind.dark => const Color(0xF81E2025),
    };
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final isDark = palette.brightness == Brightness.dark;
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final highContrast =
        MediaQuery.highContrastOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    final pillFill = isDark
        ? LingferTokens.brandPillDark
        : LingferTokens.brandPillLight;
    final activeIdx = widget.currentIndex.clamp(0, 2);

    return Container(
      key: const Key('android_m3_bottom_nav'),
      decoration: BoxDecoration(
        color: _m3Surface(palette, highContrast),
        border: Border(top: BorderSide(color: palette.divider, width: 0.9)),
      ),
      padding: EdgeInsets.only(bottom: safeBottom),
      child: SizedBox(
        height: LingferTokens.androidM3BottomBarHeight,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final totalW = constraints.maxWidth;
            final slotW = totalW / 3.0;
            const pillW = 64.0;
            final pillLeft = (_slotPos + 0.5) * slotW - pillW / 2.0;

            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragStart: (_) {
                _dragging = true;
                _lastReported = activeIdx;
                _ctrl.stop();
              },
              onHorizontalDragUpdate: (d) {
                final pos = ((d.localPosition.dx / slotW) - 0.5).clamp(
                  0.0,
                  2.0,
                );
                setState(() => _slotPos = pos);
                final nearest = pos.round().clamp(0, 2);
                if (nearest != _lastReported) {
                  _lastReported = nearest;
                  HapticFeedback.selectionClick();
                  widget.onTap(nearest);
                }
              },
              onHorizontalDragEnd: (_) {
                _dragging = false;
                _retarget(widget.currentIndex.clamp(0, 2).toDouble());
              },
              onHorizontalDragCancel: () {
                _dragging = false;
                _retarget(widget.currentIndex.clamp(0, 2).toDouble());
              },
              child: Stack(
                children: <Widget>[
                  Positioned(
                    key: const Key('android_m3_sliding_indicator'),
                    left: pillLeft,
                    top: 11,
                    width: pillW,
                    height: 32,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: pillFill,
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                  Row(
                    children: <Widget>[
                      M3NavDestination(
                        icon: CupertinoIcons.book,
                        activeIcon: CupertinoIcons.book_fill,
                        label: LingferStrings.tabLibrary,
                        selected: activeIdx == 0,
                        onTap: () => _selectTab(0),
                      ),
                      M3NavDestination(
                        icon: CupertinoIcons.bookmark,
                        activeIcon: CupertinoIcons.bookmark_fill,
                        label: LingferStrings.tabVocab,
                        selected: activeIdx == 1,
                        badgeCount: widget.vocabBadgeCount,
                        onTap: () => _selectTab(1),
                      ),
                      M3NavDestination(
                        icon: CupertinoIcons.slider_horizontal_3,
                        activeIcon: CupertinoIcons.slider_horizontal_3,
                        label: LingferStrings.tabSettings,
                        selected: activeIdx == 2,
                        onTap: () => _selectTab(2),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Material 3 left-docked side navigation rail for Android wide screens &
/// Fold inner screens (`width >= 600dp`, `P2 · 宽屏侧边导航`), preserving the
/// exact same `StatefulNavigationShell` back-stack and scroll positions.
class AndroidM3NavRail extends StatefulWidget {
  const AndroidM3NavRail({
    required this.currentIndex,
    required this.onTap,
    this.vocabBadgeCount = 0,
    super.key,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;
  final int vocabBadgeCount;

  @override
  State<AndroidM3NavRail> createState() => _AndroidM3NavRailState();
}

class _AndroidM3NavRailState extends State<AndroidM3NavRail>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  double _slotPos = 0.0;
  double _fromPos = 0.0;
  double _toPos = 0.0;

  @override
  void initState() {
    super.initState();
    final init = widget.currentIndex.clamp(0, 2).toDouble();
    _slotPos = init;
    _fromPos = init;
    _toPos = init;
    _ctrl =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 220),
        )..addListener(() {
          final t = Curves.easeOutCubic.transform(_ctrl.value);
          setState(() => _slotPos = lerpDouble(_fromPos, _toPos, t) ?? _toPos);
        });
  }

  @override
  void didUpdateWidget(covariant AndroidM3NavRail oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.currentIndex.clamp(0, 2).toDouble();
    if (oldWidget.currentIndex != widget.currentIndex ||
        (_toPos - next).abs() > 0.001) {
      _fromPos = _slotPos;
      _toPos = next;
      if (MediaQuery.disableAnimationsOf(context)) {
        _ctrl.stop();
        setState(() => _slotPos = _toPos);
      } else {
        _ctrl.forward(from: 0.0);
      }
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final isDark = palette.brightness == Brightness.dark;
    final pillFill = isDark
        ? LingferTokens.brandPillDark
        : LingferTokens.brandPillLight;
    final activeIdx = widget.currentIndex.clamp(0, 2);
    const slotH = 74.0;
    const pillW = 56.0;

    return Container(
      key: const Key('android_m3_nav_rail'),
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border(right: BorderSide(color: palette.divider, width: 0.9)),
      ),
      child: SafeArea(
        right: false,
        child: SizedBox(
          width: LingferTokens.androidM3NavRailWidth,
          height: double.infinity,
          child: _RailViewport(
            contentHeight: slotH * 3,
            child: Stack(
              children: <Widget>[
                Positioned(
                  key: const Key('android_m3_rail_sliding_indicator'),
                  left: (LingferTokens.androidM3NavRailWidth - pillW) / 2.0,
                  top: _slotPos * slotH + 10.0,
                  width: pillW,
                  height: 32,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: pillFill,
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
                Column(
                  children: <Widget>[
                    SizedBox(
                      height: slotH,
                      child: M3NavDestination(
                        icon: CupertinoIcons.book,
                        activeIcon: CupertinoIcons.book_fill,
                        label: LingferStrings.tabLibrary,
                        selected: activeIdx == 0,
                        expandRow: false,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          widget.onTap(0);
                        },
                      ),
                    ),
                    SizedBox(
                      height: slotH,
                      child: M3NavDestination(
                        icon: CupertinoIcons.bookmark,
                        activeIcon: CupertinoIcons.bookmark_fill,
                        label: LingferStrings.tabVocab,
                        selected: activeIdx == 1,
                        badgeCount: widget.vocabBadgeCount,
                        expandRow: false,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          widget.onTap(1);
                        },
                      ),
                    ),
                    SizedBox(
                      height: slotH,
                      child: M3NavDestination(
                        icon: CupertinoIcons.slider_horizontal_3,
                        activeIcon: CupertinoIcons.slider_horizontal_3,
                        label: LingferStrings.tabSettings,
                        selected: activeIdx == 2,
                        expandRow: false,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          widget.onTap(2);
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RailViewport extends StatelessWidget {
  const _RailViewport({required this.contentHeight, required this.child});
  final double contentHeight;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, bounds) {
        if (bounds.maxHeight < contentHeight) {
          return SingleChildScrollView(primary: false, child: child);
        }
        final space = (bounds.maxHeight - contentHeight).clamp(
          0.0,
          LingferTokens.space24,
        );
        return Padding(
          padding: EdgeInsets.only(top: space),
          child: child,
        );
      },
    );
  }
}
