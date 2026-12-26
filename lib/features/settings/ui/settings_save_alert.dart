import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/storage/app_preferences.dart';
import '../../../shared/widgets/secondary_button.dart';

/// A failed write can outlive a temporary banner or a closed reader sheet.
class SettingsSaveAlert extends ConsumerStatefulWidget {
  const SettingsSaveAlert({super.key});

  @override
  ConsumerState<SettingsSaveAlert> createState() => _SettingsSaveAlertState();
}

class _SettingsSaveAlertState extends ConsumerState<SettingsSaveAlert> {
  bool _busy = false, _tried = false;

  Future<void> _retry() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref.read(settingWritesProvider.notifier).retry();
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _tried = ref.read(settingWritesProvider) > 0;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(settingWritesProvider) == 0) return const SizedBox.shrink();
    final palette = LingferAppTheme.paletteOf(context);
    return Container(
      key: const Key('settings_pending_banner'),
      margin: const EdgeInsets.only(bottom: LingferTokens.space16),
      padding: const EdgeInsets.all(LingferTokens.space16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(LingferTokens.cardRadius),
        color: palette.surface,
        border: Border.all(color: palette.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              _tried ? LaunchStrings.stillUnsaved : LaunchStrings.notSaved,
              style: TextStyle(
                color: palette.ink,
                fontSize: LingferTokens.fontSizeBody,
                height: 1.5,
              ),
            ),
          ),
          const SizedBox(height: LingferTokens.space12),
          LingferSecondaryButton(
            label: _busy ? LaunchStrings.saving : LaunchStrings.retrySave,
            onPressed: _busy ? null : _retry,
          ),
        ],
      ),
    );
  }
}
