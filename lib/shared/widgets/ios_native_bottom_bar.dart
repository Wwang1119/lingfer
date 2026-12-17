import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../features/settings/data/reading_prefs.dart';
import 'floating_capsule_nav_bar.dart';

/// Returns `true` when running on a real iOS UIKit host (Simulator or physical
/// iPhone/iPad), and `false` in headless `flutter test`.
bool get isIosNativeBottomBarHostAvailable {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return false;
  if (!Platform.isIOS) return false;
  return !Platform.environment.containsKey('FLUTTER_TEST');
}

/// Switchable iOS 26+ native bottom navigation host (`P2 · 让底栏有连续感`).
///
/// Hosts `UiKitView('lingfer/ios_bottom_tab_bar')` WITHOUT wrapping in Flutter
/// `ClipRRect` or `Opacity` so UIKit's `CABackdropLayer` (`UIGlassEffect` and
/// `UITabBar` Liquid Glass) refracts the live Flutter content scrolling behind it.
///
/// Navigation state (`currentIndex`, `vocabBadgeCount`) remains 100% owned by
/// `lib/app/router.dart` (`StatefulNavigationShell`).
class IosNativeBottomBar extends StatefulWidget {
  const IosNativeBottomBar({
    required this.mode,
    required this.currentIndex,
    required this.onTap,
    this.vocabBadgeCount = 0,
    super.key,
  });

  final IosBottomBarMode mode;
  final int currentIndex;
  final ValueChanged<int> onTap;
  final int vocabBadgeCount;

  @override
  State<IosNativeBottomBar> createState() => _IosNativeBottomBarState();
}

class _IosNativeBottomBarState extends State<IosNativeBottomBar> {
  MethodChannel? _channel;
  LingferThemeKind? _lastSyncedTheme;

  Map<String, Object?> _payload(
    LingferThemeKind themeKind, {
    required bool isRouteCurrent,
  }) =>
      <String, Object?>{
        'mode': widget.mode.code,
        'selectedIndex': widget.currentIndex.clamp(0, 2),
        'badgeCount': widget.vocabBadgeCount,
        'themeKind': themeKind.name,
        'isRouteCurrent': isRouteCurrent,
      };

  void _onPlatformViewCreated(int viewId) {
    final ch = MethodChannel('lingfer/ios_bottom_tab_bar_$viewId');
    _channel = ch;
    ch.setMethodCallHandler((call) async {
      if (call.method == 'onTabSelected' && mounted) {
        final idx = call.arguments as int?;
        if (idx != null) {
          widget.onTap(idx.clamp(0, 2));
        }
      }
      return null;
    });
    _syncToNative();
  }

  bool? _lastRouteCurrent;

  void _syncToNative() {
    final ch = _channel;
    if (ch == null || !mounted) return;
    final themeKind = LingferAppTheme.paletteOf(context).kind;
    final isCurrent = ModalRoute.of(context)?.isCurrent ?? true;
    _lastSyncedTheme = themeKind;
    _lastRouteCurrent = isCurrent;
    ch.invokeMethod<void>(
      'updateState',
      _payload(themeKind, isRouteCurrent: isCurrent),
    );
  }

  @override
  void didUpdateWidget(covariant IosNativeBottomBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mode != widget.mode ||
        oldWidget.currentIndex != widget.currentIndex ||
        oldWidget.vocabBadgeCount != widget.vocabBadgeCount) {
      _syncToNative();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final currentTheme = LingferAppTheme.paletteOf(context).kind;
    final isCurrent = ModalRoute.of(context)?.isCurrent ?? true;
    if ((_lastSyncedTheme != null && _lastSyncedTheme != currentTheme) ||
        (_lastRouteCurrent != null && _lastRouteCurrent != isCurrent)) {
      _syncToNative();
    }
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    _channel = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.mode == IosBottomBarMode.flutterCapsule ||
        !isIosNativeBottomBarHostAvailable) {
      return FloatingCapsuleNavBar(
        currentIndex: widget.currentIndex,
        vocabBadgeCount: widget.vocabBadgeCount,
        onTap: widget.onTap,
      );
    }

    final palette = LingferAppTheme.paletteOf(context);
    final isRouteCurrent = ModalRoute.of(context)?.isCurrent ?? true;
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final barHeight = widget.mode == IosBottomBarMode.systemTabBar
        ? 64.0
        : LingferTokens.floatingNavHeight;

    // Important: Do NOT wrap UiKitView in ClipRRect or Opacity — superview
    // masks force offscreen compositing and prevent UIVisualEffectView /
    // UIGlassEffect from sampling the Flutter CAMetalLayer behind it.
    return ExcludeSemantics(
      excluding: !isRouteCurrent,
      child: IgnorePointer(
        ignoring: !isRouteCurrent,
        child: Padding(
          key: Key('ios_native_bottom_bar_${widget.mode.code}'),
          padding: EdgeInsets.only(bottom: safeBottom + LingferTokens.space12),
          child: SizedBox(
            width: double.infinity,
            height: barHeight,
            child: UiKitView(
              key: ValueKey<String>('uikit_nav_${widget.mode.code}'),
              viewType: 'lingfer/ios_bottom_tab_bar',
              creationParams: _payload(
                palette.kind,
                isRouteCurrent: isRouteCurrent,
              ),
              creationParamsCodec: const StandardMessageCodec(),
              onPlatformViewCreated: _onPlatformViewCreated,
            ),
          ),
        ),
      ),
    );
  }
}
