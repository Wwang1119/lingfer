import 'package:flutter/cupertino.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import 'nav_destinations.dart';
import 'nav_indicator_track.dart';

/// Material 3 docked bottom navigation bar for Android phones & Fold outer
/// screens (`width < 600dp`, `P2 · Android 独立调校`).
///
/// Uses a stable tonal surface (no expensive `BackdropFilter` blur passes) and
/// a mid-flight interruptible M3 stadium indicator pill (`64×32dp`) that also
/// supports horizontal thumb-scrubbing.
class AndroidM3BottomNavBar extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final solid =
        MediaQuery.highContrastOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    return DecoratedBox(
      key: const Key('android_m3_bottom_nav'),
      decoration: BoxDecoration(
        color: solid ? palette.surface : palette.surface.withAlpha(248),
        border: Border(top: BorderSide(color: palette.divider, width: .9)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: LingferTokens.androidM3BottomBarHeight,
          child: LayoutBuilder(
            builder: (context, bounds) {
              final slot = bounds.maxWidth / 3;
              final width = slot.clamp(0.0, 64.0);
              return NavIndicatorTrack(
                index: currentIndex,
                onSelected: onTap,
                slotWidth: slot,
                indicator: (position) => Positioned(
                  key: const Key('android_m3_sliding_indicator'),
                  left: (position + .5) * slot - width / 2,
                  top: 11,
                  width: width,
                  height: 32,
                  child: const _NavPill(),
                ),
                destinations: NavDestinations(
                  index: currentIndex,
                  count: vocabBadgeCount,
                  onTap: onTap,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _NavPill extends StatelessWidget {
  const _NavPill();
  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.brightness == Brightness.dark
            ? LingferTokens.brandPillDark
            : LingferTokens.brandPillLight,
        borderRadius: BorderRadius.circular(LingferTokens.cardRadius),
      ),
    );
  }
}

/// Fold inner screens (`width >= 600dp`, `P2 · 宽屏侧边导航`), preserving the
/// exact same `StatefulNavigationShell` back-stack and scroll positions.
class AndroidM3NavRail extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    const slot = 74.0;
    const width = 56.0;
    return DecoratedBox(
      key: const Key('android_m3_nav_rail'),
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border(right: BorderSide(color: palette.divider, width: .9)),
      ),
      child: SafeArea(
        right: false,
        child: SizedBox(
          width: LingferTokens.androidM3NavRailWidth,
          height: double.infinity,
          child: _RailViewport(
            index: currentIndex,
            slot: slot,
            child: NavIndicatorTrack(
              index: currentIndex,
              onSelected: onTap,
              indicator: (position) => Positioned(
                key: const Key('android_m3_rail_sliding_indicator'),
                left: (LingferTokens.androidM3NavRailWidth - width) / 2,
                top: position * slot + 10,
                width: width,
                height: 32,
                child: const _NavPill(),
              ),
              destinations: NavDestinations(
                index: currentIndex,
                count: vocabBadgeCount,
                onTap: onTap,
                railHeight: slot,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A folded device in landscape may have room for only one or two tabs
/// above the keyboard. Scroll to the selected tab after an external change.
class _RailViewport extends StatefulWidget {
  const _RailViewport({
    required this.index,
    required this.slot,
    required this.child,
  });
  final int index;
  final double slot;
  final Widget child;
  @override
  State<_RailViewport> createState() => _RailViewportState();
}

class _RailViewportState extends State<_RailViewport> {
  final _scroll = ScrollController(keepScrollOffset: false);
  double? _height;

  void _reveal() {
    if (!mounted || !_scroll.hasClients) return;
    final position = _scroll.position;
    final start = widget.index.clamp(0, 2) * widget.slot;
    final end = start + widget.slot;
    if (start < position.pixels ||
        end > position.pixels + position.viewportDimension) {
      final offset = (start + (widget.slot - position.viewportDimension) / 2)
          .clamp(0.0, position.maxScrollExtent);
      _scroll.jumpTo(offset);
    }
  }

  @override
  void didUpdateWidget(_RailViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) _height = null;
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final contentHeight = widget.slot * 3;
      if (_height != bounds.maxHeight) {
        _height = bounds.maxHeight;
        if (_height! < contentHeight) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
        }
      }
      if (bounds.maxHeight < contentHeight) {
        return SingleChildScrollView(
          controller: _scroll,
          primary: false,
          child: widget.child,
        );
      }
      final space = (bounds.maxHeight - contentHeight).clamp(
        0.0,
        LingferTokens.space24,
      );
      return Padding(
        padding: EdgeInsets.only(top: space),
        child: widget.child,
      );
    },
  );
}
