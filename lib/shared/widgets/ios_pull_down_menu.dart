import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import 'selectable_action.dart';

/// Testable override allowing headless tests to verify whether native iOS
/// `UIMenu` hosting is active. Defaults to `true` on real iOS runtime
/// (`!kIsWeb && Platform.isIOS && defaultTargetPlatform == TargetPlatform.iOS`).
@visibleForTesting
bool? debugForceNativeIosPullDownMenu;

bool shouldUseNativeIosPullDownMenu(TargetPlatform platform) {
  final forced = debugForceNativeIosPullDownMenu;
  if (forced != null) return forced;
  if (kIsWeb) return false;
  return Platform.isIOS && platform == TargetPlatform.iOS;
}

/// Single action descriptor inside an iOS native `UIMenu` (`Scheme A`).
@immutable
class IosPullDownMenuItem {
  const IosPullDownMenuItem({
    required this.id,
    required this.title,
    this.subtitle,
    this.sfSymbol,
    this.fallbackSfSymbol,
    this.selected = false,
    this.destructive = false,
  });

  final String id;
  final String title;
  final String? subtitle;
  final String? sfSymbol;
  final String? fallbackSfSymbol;
  final bool selected;
  final bool destructive;

  Map<String, dynamic> toMap() => <String, dynamic>{
    'id': id,
    'title': title,
    if (subtitle != null && subtitle!.isNotEmpty) 'subtitle': subtitle,
    if (sfSymbol != null && sfSymbol!.isNotEmpty) 'sfSymbol': sfSymbol,
    if (fallbackSfSymbol != null && fallbackSfSymbol!.isNotEmpty)
      'fallbackSfSymbol': fallbackSfSymbol,
    'selected': selected,
    'destructive': destructive,
  };
}

/// Wraps [child] with an overlaid native UIKit `UIButton` (`showsMenuAsPrimaryAction`)
/// on iOS so tapping or pressing-and-gliding invokes Apple's native frosted /
/// Liquid Glass `UIMenu` with real Taptic Engine feedback.
///
/// On non-iOS platforms (Android, macOS, or headless tests), delegates cleanly
/// to [onFallbackTap].
class IosPullDownMenuAnchor extends StatefulWidget {
  const IosPullDownMenuAnchor({
    required this.sections,
    required this.onSelected,
    required this.onFallbackTap,
    required this.child,
    this.enabled = true,
    required this.accessibilityLabel,
    this.onMenuVisibilityChanged,
    super.key,
  });

  final List<List<IosPullDownMenuItem>> sections;
  final ValueChanged<String> onSelected;
  final VoidCallback onFallbackTap;
  final Widget child;
  final bool enabled;
  final String accessibilityLabel;
  final ValueChanged<bool>? onMenuVisibilityChanged;

  @override
  State<IosPullDownMenuAnchor> createState() => _IosPullDownMenuAnchorState();
}

class _IosPullDownMenuAnchorState extends State<IosPullDownMenuAnchor> {
  MethodChannel? _channel;
  Timer? _watchdog;
  bool _fallback = false;
  bool _native = false;
  bool _active = false;
  bool _open = false;
  int _revision = 0;
  int _generation = 0;
  int _lastPresentation = 0;
  String? _signature;
  Map<String, Object> _config = const {};

  void _invalidatePresentation() {
    if (!_open) return;
    _open = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_open) widget.onMenuVisibilityChanged?.call(false);
    });
  }

  void _detach() {
    _generation++;
    _watchdog?.cancel();
    _watchdog = null;
    _channel?.setMethodCallHandler(null);
    _channel = null;
    _signature = null;
    _lastPresentation = 0;
  }

  void _recover() {
    if (!mounted || !_native) return;
    _invalidatePresentation();
    _detach();
    setState(() {
      _fallback = true;
      _native = false;
    });
  }

  void _created(int viewId, int generation) {
    if (!mounted || !_native || generation != _generation) return;
    _watchdog?.cancel();
    _watchdog = null;
    _channel?.setMethodCallHandler(null);
    final ch = MethodChannel('lingfer/ios_pull_down_menu_$viewId');
    _channel = ch;
    ch.setMethodCallHandler((call) async {
      final event = call.arguments;
      if (!mounted ||
          !identical(_channel, ch) ||
          !_active ||
          call.method != 'onMenuVisibilityChanged' ||
          event is! Map ||
          event['revision'] != _revision ||
          ModalRoute.of(context)?.isCurrent == false) {
        return false;
      }
      final token = event['presentation'];
      final visible = event['visible'];
      if (token is! int || visible is! bool) return false;
      if (visible) {
        if (token <= _lastPresentation) return false;
        _lastPresentation = token;
        _open = true;
        widget.onMenuVisibilityChanged?.call(true);
        return true;
      }
      if (!_open || token != _lastPresentation) return false;
      _open = false;
      widget.onMenuVisibilityChanged?.call(false);
      final id = event['selectedId'];
      if (id is String &&
          widget.sections.any(
            (section) => section.any((item) => item.id == id),
          )) {
        widget.onSelected(id);
      }
      return true;
    });
    unawaited(_sync(ch));
  }

  Future<void> _sync(MethodChannel channel) async {
    final revision = _revision;
    bool? acknowledged;
    try {
      acknowledged = await channel
          .invokeMethod<bool>('updateConfig', _config)
          .timeout(const Duration(seconds: 1));
    } catch (_) {
      // The Flutter menu offers all actions when UIKit is unavailable.
    }
    if (mounted &&
        identical(channel, _channel) &&
        revision == _revision &&
        acknowledged != true) {
      _recover();
    }
  }

  void _prepare(LingferThemeKind theme) {
    final current =
        widget.enabled &&
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.of(context)?.isCurrent ?? true);
    _active = current;
    final config = <String, Object>{
      'themeKind': theme.name,
      'enabled': current,
      'accessibilityLabel': widget.accessibilityLabel,
      'sections': [
        for (final section in widget.sections)
          [for (final item in section) item.toMap()],
      ],
    };
    final signature = jsonEncode(config);
    if (signature == _signature) return;
    _invalidatePresentation();
    _signature = signature;
    _config = {...config, 'revision': ++_revision};
    final channel = _channel;
    if (channel != null) {
      unawaited(_sync(channel));
    } else if (current) {
      _watchdog ??= Timer(const Duration(seconds: 2), _recover);
    } else {
      _watchdog?.cancel();
      _watchdog = null;
    }
  }

  @override
  void dispose() {
    _detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final available =
        !_fallback &&
        shouldUseNativeIosPullDownMenu(Theme.of(context).platform);
    final empty =
        MediaQuery.sizeOf(context).isEmpty ||
        View.of(context).physicalSize.isEmpty;
    if (!available || empty) {
      if (_native) {
        _invalidatePresentation();
        _detach();
        _native = false;
      }
      if (empty) return IgnorePointer(child: widget.child);
      if (!widget.enabled) {
        return Semantics(
          button: true,
          enabled: false,
          label: widget.accessibilityLabel,
          excludeSemantics: true,
          child: IgnorePointer(child: widget.child),
        );
      }
      return SelectableAction.button(
        label: widget.accessibilityLabel,
        onTap: () {
          if (ModalRoute.of(context)?.isCurrent == false ||
              !TickerMode.valuesOf(context).enabled) {
            return;
          }
          HapticFeedback.lightImpact();
          widget.onFallbackTap();
        },
        child: widget.child,
      );
    }
    _native = true;
    _prepare(LingferAppTheme.paletteOf(context).kind);
    final generation = _generation;
    return Stack(
      alignment: Alignment.center,
      children: [
        ExcludeSemantics(child: IgnorePointer(child: widget.child)),
        Positioned.fill(
          child: IgnorePointer(
            ignoring: !_active,
            child: UiKitView(
              viewType: 'lingfer/ios_pull_down_menu',
              creationParams: _config,
              creationParamsCodec: const StandardMessageCodec(),
              onPlatformViewCreated: (id) => _created(id, generation),
            ),
          ),
        ),
      ],
    );
  }
}
