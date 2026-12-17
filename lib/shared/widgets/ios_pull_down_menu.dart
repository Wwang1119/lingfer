import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';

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
    this.accessibilityLabel,
    this.onMenuVisibilityChanged,
    super.key,
  });

  final List<List<IosPullDownMenuItem>> sections;
  final ValueChanged<String> onSelected;
  final VoidCallback onFallbackTap;
  final Widget child;
  final bool enabled;
  final String? accessibilityLabel;
  final ValueChanged<bool>? onMenuVisibilityChanged;

  @override
  State<IosPullDownMenuAnchor> createState() => _IosPullDownMenuAnchorState();
}

class _IosPullDownMenuAnchorState extends State<IosPullDownMenuAnchor> {
  MethodChannel? _viewChannel;
  String? _lastConfigSignature;

  Map<String, dynamic> _buildConfigMap(LingferThemeKind themeKind) {
    return <String, dynamic>{
      'themeKind': themeKind.name,
      'enabled': widget.enabled,
      if (widget.accessibilityLabel != null)
        'accessibilityLabel': widget.accessibilityLabel,
      'sections': <List<Map<String, dynamic>>>[
        for (final section in widget.sections)
          <Map<String, dynamic>>[
            for (final item in section) item.toMap(),
          ],
      ],
    };
  }

  String _signatureOf(Map<String, dynamic> config) => config.toString();

  void _onPlatformViewCreated(int viewId, LingferThemeKind themeKind) {
    final ch = MethodChannel('lingfer/ios_pull_down_menu_$viewId');
    _viewChannel = ch;
    ch.setMethodCallHandler((call) async {
      if (!mounted) return;
      switch (call.method) {
        case 'onMenuVisibilityChanged':
          final isOpen = call.arguments == true;
          widget.onMenuVisibilityChanged?.call(isOpen);
        case 'onItemSelected':
          final id = (call.arguments as String?)?.trim() ?? '';
          if (id.isNotEmpty) {
            widget.onSelected(id);
          }
      }
    });
    _syncConfigIfNeeded(themeKind, force: true);
  }

  void _syncConfigIfNeeded(LingferThemeKind themeKind, {bool force = false}) {
    final ch = _viewChannel;
    if (ch == null) return;
    final config = _buildConfigMap(themeKind);
    final sig = _signatureOf(config);
    if (!force && sig == _lastConfigSignature) return;
    _lastConfigSignature = sig;
    ch.invokeMethod<void>('updateConfig', config);
  }

  @override
  void dispose() {
    _viewChannel?.setMethodCallHandler(null);
    _viewChannel = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final platform = Theme.of(context).platform;

    if (!shouldUseNativeIosPullDownMenu(platform)) {
      _viewChannel?.setMethodCallHandler(null);
      _viewChannel = null;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.enabled
            ? () {
                HapticFeedback.lightImpact();
                widget.onFallbackTap();
              }
            : null,
        child: widget.child,
      );
    }

    final mediaSize = MediaQuery.sizeOf(context);
    final viewPhysicalSize = View.maybeOf(context)?.physicalSize;
    if (mediaSize.isEmpty ||
        (viewPhysicalSize != null && viewPhysicalSize.isEmpty)) {
      return IgnorePointer(child: widget.child);
    }

    final initialParams = _buildConfigMap(palette.kind);
    _syncConfigIfNeeded(palette.kind);

    return Stack(
      alignment: Alignment.center,
      children: <Widget>[
        IgnorePointer(child: widget.child),
        Positioned.fill(
          child: UiKitView(
            viewType: 'lingfer/ios_pull_down_menu',
            creationParams: initialParams,
            creationParamsCodec: const StandardMessageCodec(),
            onPlatformViewCreated: (id) =>
                _onPlatformViewCreated(id, palette.kind),
          ),
        ),
      ],
    );
  }
}
