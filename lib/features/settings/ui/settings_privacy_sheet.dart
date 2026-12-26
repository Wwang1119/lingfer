import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/developer_strings.dart';
import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/ai/ai_client.dart';
import '../../../shared/widgets/widgets.dart';
import '../../learning_sync/domain/learning_scope.dart';
import 'settings_ai_cache.dart';

/// Inspectable privacy processing scope & deletion instructions sheet (`R3`).
/// Accurately covers local storage, automatic scroll-stop contextual prefetch &
/// Parallel-mode translation, manual lookup/guide/OCR cleanup, and deletion paths.
class SettingsPrivacySheet extends ConsumerWidget {
  const SettingsPrivacySheet({super.key});

  /// Use the same disclosure and explicit session switch from the reader.
  /// Visiting or dismissing the sheet never enables network access.
  static Future<void> showForReading(BuildContext context) =>
      LingferBottomSheetShell.show<void>(
        context: context,
        builder: (_) => const SettingsPrivacySheet(),
      );

  Widget _scope(
    LingferPalette palette,
    IconData icon,
    String title,
    String note,
  ) => _PrivacyScopeSection(
    icon: icon,
    title: title,
    description: note,
    palette: palette,
  );

  List<Widget> _sections(
    LingferPalette palette,
    AiClient ai, {
    required bool pilot,
  }) => <Widget>[
    _scope(
      palette,
      CupertinoIcons.device_phone_portrait,
      LingferStrings.privacyScopeLocalTitle,
      LingferStrings.privacyScopeLocalDesc,
    ),
    _scope(
      palette,
      CupertinoIcons.arrow_2_circlepath,
      LingferStrings.privacyScopeAutoAiTitle,
      LingferStrings.privacyScopeAutoAiDesc,
    ),
    _scope(
      palette,
      CupertinoIcons.hand_point_right,
      LingferStrings.privacyScopeManualAiTitle,
      LingferStrings.privacyScopeManualAiDesc,
    ),
    if (ai.developerProxyActive)
      ValueListenableBuilder(
        valueListenable: ai.consentRevision,
        builder: (_, _, _) {
          final target = ai.developerDestination;
          return target == null
              ? const SizedBox.shrink()
              : Column(
                  children: [
                    _scope(
                      palette,
                      CupertinoIcons.cloud,
                      LingferDeveloperStrings.active,
                      LingferDeveloperStrings.disclosure(target),
                    ),
                    LingferSecondaryButton(
                      label: LingferDeveloperStrings.stop,
                      onPressed: ai.stopDeveloperProxy,
                    ),
                  ],
                );
        },
      ),
    if (ai.canEnableAliyun)
      Column(
        children: [
          _scope(
            palette,
            CupertinoIcons.cloud,
            LingferPrivacyStrings.optInTitle,
            LingferPrivacyStrings.optInNote,
          ),
          _SessionSwitch(ai: ai),
        ],
      ),
    Column(
      children: [
        _scope(
          palette,
          CupertinoIcons.tray,
          LingferPrivacyStrings.cache,
          LingferPrivacyStrings.cacheNote,
        ),
        const SettingsAiCache(),
      ],
    ),
    if (pilot)
      _scope(
        palette,
        CupertinoIcons.cloud,
        LingferPrivacyStrings.pilot,
        LingferPrivacyStrings.pilotNote,
      ),
    _scope(
      palette,
      CupertinoIcons.trash,
      LingferStrings.privacyScopeDeleteTitle,
      LingferStrings.privacyScopeDeleteDesc,
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ai = ref.watch(aiClientProvider);
    final palette = LingferAppTheme.paletteOf(context);
    final sections = _sections(
      palette,
      ai,
      pilot: ref.watch(learningPilotProvider),
    );
    return LingferBottomSheetShell(
      title: LingferStrings.privacyDetailSheetTitle,
      maxHeightFactor: .9,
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
            children: [
              for (final (index, section) in sections.indexed) ...[
                if (index > 0) Container(height: 1, color: palette.divider),
                section,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SessionSwitch extends StatelessWidget {
  const _SessionSwitch({required this.ai});
  final AiClient ai;
  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        LingferTokens.space16,
        0,
        LingferTokens.space16,
        LingferTokens.space16,
      ),
      child: MergeSemantics(
        child: Row(
          children: [
            Expanded(
              child: Text(
                LingferPrivacyStrings.optIn,
                style: TextStyle(color: palette.ink),
              ),
            ),
            const SizedBox(width: LingferTokens.space8),
            ValueListenableBuilder(
              valueListenable: ai.consentRevision,
              builder: (context, revision, child) => CupertinoSwitch(
                key: const Key('allow_aliyun_ai'),
                value: ai.aliyunAllowed,
                onChanged: ai.allowAliyunForSession,
              ),
            ),
          ],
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
