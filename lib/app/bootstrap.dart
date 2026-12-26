import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/storage/book_storage_paths.dart';
import 'app.dart';
import 'launch_surface.dart';
import 'theme/app_theme.dart';

/// Render an accessible first frame before requesting storage. Wait for the
/// real local settings before constructing any account, inbox or sync service.
class LingferBootstrap extends StatefulWidget {
  const LingferBootstrap({
    this.prepareBooks,
    this.readPreferences,
    this.child = const LingferApp(),
    this.timeout = const Duration(seconds: 15),
    super.key,
  });

  final Future<void> Function()? prepareBooks;
  final Future<SharedPreferences> Function()? readPreferences;
  final Widget child;
  final Duration timeout;

  @override
  State<LingferBootstrap> createState() => _LingferBootstrapState();
}

class _LingferBootstrapState extends State<LingferBootstrap> {
  SharedPreferences? _prefs;
  LaunchFailure? _failure;
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    if (_opening || !mounted) return;
    _opening = true;
    if (_failure != null) setState(() => _failure = null);
    var step = LaunchFailure.storage;
    try {
      final prepare = widget.prepareBooks;
      if (prepare == null) {
        await BookStoragePaths.initialize().timeout(widget.timeout);
      } else {
        await prepare().timeout(widget.timeout);
      }
      if (!mounted) return;
      step = LaunchFailure.preferences;
      final read = widget.readPreferences ?? SharedPreferences.getInstance;
      final prefs = await read().timeout(widget.timeout);
      if (mounted) setState(() => _prefs = prefs);
    } catch (_) {
      if (mounted) setState(() => _failure = step);
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefs = _prefs;
    if (prefs == null) {
      return LaunchSurface(failure: _failure, onRetry: _open);
    }
    return ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: widget.child,
    );
  }
}
