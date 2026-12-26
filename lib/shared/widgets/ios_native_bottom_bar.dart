import 'dart:async';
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
class IosNativeBottomBar extends StatelessWidget {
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
  Widget build(BuildContext context) {
    if (mode == IosBottomBarMode.flutterCapsule ||
        !isIosNativeBottomBarHostAvailable) {
      return FloatingCapsuleNavBar(
        currentIndex: currentIndex,
        vocabBadgeCount: vocabBadgeCount,
        onTap: onTap,
      );
    }
    if (MediaQuery.sizeOf(context).isEmpty ||
        View.of(context).physicalSize.isEmpty) {
      return const SizedBox.shrink();
    }
    return IosTabHost(
      key: ValueKey(mode),
      mode: mode,
      currentIndex: currentIndex,
      vocabBadgeCount: vocabBadgeCount,
      onTap: onTap,
    );
  }
}

/// One native instance per selected style. Fall back for this mount only if
/// the platform view does not attach. Do not alter the user's preference.
class IosTabHost extends StatefulWidget {
  const IosTabHost({
    required this.mode,
    required this.currentIndex,
    required this.vocabBadgeCount,
    required this.onTap,
    super.key,
  });
  final IosBottomBarMode mode;
  final int currentIndex;
  final int vocabBadgeCount;
  final ValueChanged<int> onTap;
  @override
  State<IosTabHost> createState() => _IosTabHostState();
}

class _IosTabHostState extends State<IosTabHost> {
  MethodChannel? _channel;
  int _generation = 0;
  int _request = 0;
  bool _fallback = false;
  bool _active = true;
  LingferThemeKind? _theme;
  Timer? _timeout;
  Timer? _retry;

  Map<String, Object?> get _payload => <String, Object?>{
    'mode': widget.mode.code,
    'selectedIndex': widget.currentIndex.clamp(0, 2),
    'badgeCount': widget.vocabBadgeCount.clamp(0, 0x7fffffff),
    'themeKind': _theme!.name,
    'isRouteCurrent': _active,
  };

  void _detach() {
    _request++;
    _timeout?.cancel();
    _retry?.cancel();
    _channel?.setMethodCallHandler(null);
    _channel = null;
  }

  void _start() {
    _timeout?.cancel();
    if (!_active || _channel != null || _fallback) return;
    _timeout = Timer(const Duration(seconds: 2), _recover);
  }

  void _recover() {
    if (!mounted || !_active || _fallback) return;
    _detach();
    setState(() {
      if (_generation >= 1) {
        _fallback = true;
      } else {
        _generation++;
        _start();
      }
    });
  }

  void _created(int id, int generation) {
    if (!mounted || _fallback || generation != _generation) return;
    _detach();
    final channel = MethodChannel('lingfer/ios_bottom_tab_bar_$id');
    _channel = channel;
    channel.setMethodCallHandler((call) async {
      final index = call.arguments;
      if (call.method != 'onTabSelected' ||
          index is! int ||
          index < 0 ||
          index > 2 ||
          !mounted ||
          !identical(channel, _channel) ||
          !_active ||
          ModalRoute.of(context)?.isCurrent == false) {
        return false;
      }
      widget.onTap(index);
      return true;
    });
    // The creation callback can precede the first UIKit layout pass.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && identical(channel, _channel)) _sync();
    });
  }

  Future<void> _sync({bool retry = false}) async {
    final channel = _channel;
    if (!mounted || channel == null || _fallback) return;
    final serial = ++_request;
    _retry?.cancel();
    bool? attached;
    try {
      attached = await channel
          .invokeMethod<bool>('updateState', _payload)
          .timeout(const Duration(milliseconds: 800));
    } catch (_) {
      // A timeout and a detached view are both recoverable without a restart.
    }
    if (!mounted ||
        serial != _request ||
        !identical(channel, _channel) ||
        !_active ||
        attached == true) {
      return;
    }
    if (retry) {
      _recover();
    } else {
      _retry = Timer(const Duration(milliseconds: 140), () {
        if (mounted && serial == _request && identical(channel, _channel)) {
          _sync(retry: true);
        }
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final current = ModalRoute.of(context)?.isCurrent ?? true;
    final theme = LingferAppTheme.paletteOf(context).kind;
    if (_theme == theme && _active == current) return;
    _theme = theme;
    _active = current;
    if (_channel == null) {
      _start();
    } else {
      _sync();
    }
  }

  @override
  void didUpdateWidget(IosTabHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.mode != oldWidget.mode ||
        oldWidget.currentIndex != widget.currentIndex ||
        oldWidget.vocabBadgeCount != widget.vocabBadgeCount) {
      _sync();
    }
  }

  @override
  void dispose() {
    _detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_fallback) {
      return FloatingCapsuleNavBar(
        currentIndex: widget.currentIndex,
        vocabBadgeCount: widget.vocabBadgeCount,
        onTap: widget.onTap,
      );
    }
    final generation = _generation;
    final height = widget.mode == IosBottomBarMode.systemTabBar
        ? 64.0
        : LingferTokens.floatingNavHeight;
    // Avoid masks or opacity on the platform view. The glass backdrop needs
    // the pixels in the Flutter layer behind it.
    return ExcludeSemantics(
      excluding: !_active,
      child: IgnorePointer(
        ignoring: !_active,
        child: SafeArea(
          top: false,
          child: Padding(
            key: Key('ios_native_bottom_bar_${widget.mode.code}'),
            padding: const EdgeInsets.only(bottom: LingferTokens.space12),
            child: SizedBox(
              width: double.infinity,
              height: height,
              child: UiKitView(
                key: ValueKey('uikit_nav_${widget.mode.code}_$generation'),
                viewType: 'lingfer/ios_bottom_tab_bar',
                creationParams: _payload,
                creationParamsCodec: const StandardMessageCodec(),
                onPlatformViewCreated: (id) => _created(id, generation),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
