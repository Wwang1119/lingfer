import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/ai/ai_client.dart';
import '../../../shared/widgets/widgets.dart';

final _countProvider = StreamProvider.autoDispose<int>(
  (ref) => ref.watch(aiClientProvider).watchCacheCount(),
);

/// Never display text from a cached response. Only the current profile's
/// count is observed and only an explicit confirmation can remove entries.
class SettingsAiCache extends ConsumerStatefulWidget {
  const SettingsAiCache({super.key});

  @override
  ConsumerState<SettingsAiCache> createState() => _SettingsAiCacheState();
}

class _SettingsAiCacheState extends ConsumerState<SettingsAiCache> {
  bool _busy = false;
  String? _error;

  Future<void> _clear() async {
    if (_busy) return;
    final ai = ref.read(aiClientProvider);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final confirmed = await showLingferPlatformAlertDialog(
        context: context,
        title: LingferPrivacyStrings.clearTitle,
        message:
            LingferPrivacyStrings.clearNote +
            (ai.canEnableAliyun || ai.developerProxyActive
                ? LingferPrivacyStrings.clearAndStop
                : ''),
        confirmLabel: LingferPrivacyStrings.clear,
        cancelLabel: LingferStrings.cancel,
        isDestructive: true,
      );
      if (confirmed != true ||
          !mounted ||
          !identical(ai, ref.read(aiClientProvider))) {
        return;
      }
      await ai.clearLocalCache();
    } catch (_) {
      if (mounted) setState(() => _error = LingferPrivacyStrings.failed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final count = ref.watch(_countProvider);
    final palette = LingferAppTheme.paletteOf(context);
    final n = count.asData?.value;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        LingferTokens.space16,
        0,
        LingferTokens.space16,
        LingferTokens.space12,
      ),
      child: Wrap(
        spacing: LingferTokens.space12,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (n != null)
            Semantics(
              liveRegion: true,
              child: Text(
                LingferPrivacyStrings.count(n),
                style: TextStyle(color: palette.inkSecondary),
              ),
            )
          else if (count.hasError)
            Text(
              LingferPrivacyStrings.unavailable,
              style: TextStyle(color: palette.inkSecondary),
            ),
          if (count.hasError)
            CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: () => ref.invalidate(_countProvider),
              child: const Text(LingferPrivacyStrings.retry),
            )
          else if (n != null && n > 0)
            CupertinoButton(
              key: const Key('clear_ai_cache'),
              padding: EdgeInsets.zero,
              minimumSize: const Size.square(LingferTokens.minTouchTarget),
              onPressed: _busy ? null : _clear,
              child: Text(
                LingferPrivacyStrings.clear,
                style: TextStyle(color: palette.danger),
              ),
            ),
          if (_error != null)
            Semantics(
              liveRegion: true,
              child: Text(_error!, style: TextStyle(color: palette.danger)),
            ),
        ],
      ),
    );
  }
}
