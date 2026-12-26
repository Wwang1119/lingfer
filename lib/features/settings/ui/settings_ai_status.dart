import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/developer_strings.dart';
import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/ai/ai_client.dart';
import 'settings_privacy_sheet.dart';

/// A shortcut to the same disclosure. Tapping the row never grants consent.
class SettingsAiStatus extends ConsumerWidget {
  const SettingsAiStatus({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ai = ref.watch(aiClientProvider);
    final palette = LingferAppTheme.paletteOf(context);
    return ValueListenableBuilder(
      valueListenable: ai.consentRevision,
      builder: (context, revision, child) {
        final state = ai.developerProxyActive
            ? LingferDeveloperStrings.active
            : !ai.canEnableAliyun
            ? LingferPrivacyStrings.disabled
            : ai.aliyunAllowed
            ? LingferPrivacyStrings.on
            : LingferPrivacyStrings.off;
        return CupertinoButton(
          key: const Key('settings_ai_privacy'),
          padding: const EdgeInsets.symmetric(vertical: LingferTokens.space8),
          minimumSize: const Size.square(LingferTokens.minTouchTarget),
          onPressed: () => SettingsPrivacySheet.showForReading(context),
          child: Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: LingferTokens.space8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      LingferPrivacyStrings.online,
                      style: TextStyle(
                        color: palette.ink,
                        fontSize: LingferTokens.fontSizeBody - 1,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      state,
                      style: TextStyle(
                        fontSize: LingferTokens.fontSizeCaption,
                        color: ai.aliyunAllowed || ai.developerProxyActive
                            ? palette.brand
                            : palette.inkSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: LingferTokens.space8),
              Icon(
                CupertinoIcons.chevron_right,
                size: 16,
                color: palette.inkSecondary,
              ),
            ],
          ),
        );
      },
    );
  }
}
