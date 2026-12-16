import 'package:flutter/cupertino.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';

/// Inspectable privacy processing scope & deletion instructions sheet (`R3`).
/// Accurately covers local storage, automatic scroll-stop contextual prefetch &
/// Parallel-mode translation, manual lookup/guide/OCR cleanup, and deletion paths.
class SettingsPrivacySheet extends StatelessWidget {
  const SettingsPrivacySheet({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);

    return LingferBottomSheetShell(
      title: LingferStrings.privacyDetailSheetTitle,
      maxHeightFactor: 0.84,
      child: SingleChildScrollView(
        child: Container(
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(LingferTokens.cardRadius),
            border: Border.all(color: palette.divider),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _PrivacyScopeSection(
                icon: CupertinoIcons.device_phone_portrait,
                title: LingferStrings.privacyScopeLocalTitle,
                description: LingferStrings.privacyScopeLocalDesc,
                palette: palette,
              ),
              Container(height: 1, color: palette.divider),
              _PrivacyScopeSection(
                icon: CupertinoIcons.arrow_2_circlepath,
                title: LingferStrings.privacyScopeAutoAiTitle,
                description: LingferStrings.privacyScopeAutoAiDesc,
                palette: palette,
              ),
              Container(height: 1, color: palette.divider),
              _PrivacyScopeSection(
                icon: CupertinoIcons.hand_point_right,
                title: LingferStrings.privacyScopeManualAiTitle,
                description: LingferStrings.privacyScopeManualAiDesc,
                palette: palette,
              ),
              Container(height: 1, color: palette.divider),
              _PrivacyScopeSection(
                icon: CupertinoIcons.trash,
                title: LingferStrings.privacyScopeDeleteTitle,
                description: LingferStrings.privacyScopeDeleteDesc,
                palette: palette,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PrivacyScopeSection extends StatelessWidget {
  const _PrivacyScopeSection({
    required this.icon,
    required this.title,
    required this.description,
    required this.palette,
  });

  final IconData icon;
  final String title;
  final String description;
  final LingferPalette palette;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(LingferTokens.space16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 18, color: palette.brand),
          ),
          const SizedBox(width: LingferTokens.space12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: TextStyle(
                    color: palette.ink,
                    fontSize: LingferTokens.fontSizeCaption + 2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: LingferTokens.space4),
                Text(
                  description,
                  style: TextStyle(
                    color: palette.inkSecondary,
                    fontSize: LingferTokens.fontSizeCaption,
                    height: 1.48,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
