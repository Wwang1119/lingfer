import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// UIKit can change its reduce-transparency setting while the app is in the
/// background. A late platform reply must not undo a newer setting.
mixin IosReduceTransparency<T extends StatefulWidget> on State<T> {
  static const _channel = MethodChannel('lingfer/ios_accessibility');
  _TransparencyListener? _listener;
  int _request = 0;
  bool _reduce = false;

  bool get iosReduceTransparency => _reduce;

  @override
  void initState() {
    super.initState();
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      _listener = _TransparencyListener(_refresh);
      WidgetsBinding.instance.addObserver(_listener!);
      _refresh();
    }
  }

  Future<void> _refresh() async {
    final request = ++_request;
    try {
      final enabled = await _channel.invokeMethod<bool>(
        'isReduceTransparencyEnabled',
      );
      if (mounted &&
          request == _request &&
          enabled != null &&
          enabled != _reduce) {
        setState(() => _reduce = enabled);
      }
    } on PlatformException {
      // Keep the last setting while the host view reconnects.
    } on MissingPluginException {
      // The Flutter fallback can also run without a UIKit host.
    }
  }

  @override
  void dispose() {
    _request++;
    final listener = _listener;
    if (listener != null) WidgetsBinding.instance.removeObserver(listener);
    super.dispose();
  }
}

class _TransparencyListener with WidgetsBindingObserver {
  _TransparencyListener(this.refresh);
  final VoidCallback refresh;

  @override
  void didChangeAccessibilityFeatures() => refresh();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh();
  }
}
