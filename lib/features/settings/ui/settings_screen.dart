import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/ai/ai_dev_channel.dart';
import '../../../core/platform/app_version_info.dart';
import '../../../shared/widgets/widgets.dart';
import '../../auth/ui/settings_account_card.dart';
import '../../learning_sync/domain/learning_scope.dart';
import '../../learning_sync/ui/learning_sheet.dart';
import '../../reader/ui/gloss_foreground_painter.dart';
import '../../reader/ui/pdf_pure_marks_painter.dart';
import '../data/reading_prefs.dart';
import 'dev_ai_config_sheet.dart';
import 'settings_cards.dart';
import 'settings_language_sheet.dart';
import 'settings_privacy_sheet.dart';
import 'settings_vocab_profile_card.dart';

/// Settings screen (`R3 · 设置只解释选择的后果`):
/// consequence-focused copy, hidden unconfigured account entry, platform-adaptive
/// source language picker, unified interactive sample, refined editorial contrast,
/// and accurate near-action + inspectable privacy scope.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  int _versionTapCount = 0;

  void _handleVersionBadgeTap(BuildContext context) {
    if (!kEnableDevAiChannel) return;
    _versionTapCount += 1;
    if (_versionTapCount >= 7) {
      _versionTapCount = 0;
      LingferBottomSheetShell.show<void>(
        context: context,
        useRootNavigator: true,
        builder: (_) => const DevAiConfigSheet(),
      );
    }
  }

  void _openLanguagePicker(BuildContext context) {
    LingferBottomSheetShell.show<void>(
      context: context,
      useRootNavigator: true,
      builder: (_) => const SettingsLanguagePickerSheet(),
    );
  }

  void _openPrivacyDetail(BuildContext context) {
    LingferBottomSheetShell.show<void>(
      context: context,
      useRootNavigator: true,
      builder: (_) => const SettingsPrivacySheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final currentKind = ref.watch(themeKindProvider);
    final prefs = ref.watch(readingPrefsProvider);
    final showAccount = isSettingsAccountEntryVisible(ref);
    final versionLabel =
        ref.watch(appVersionInfoProvider).asData?.value.displayBadge() ??
        fallbackAppVersionLabel();

    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: LingferTokens.tabletPageMaxWidth,
            ),
            child: ListView(
              primary: true,
              padding: EdgeInsets.fromLTRB(
                LingferTokens.pageHorizontalPadding(context),
                LingferTokens.space24,
                LingferTokens.pageHorizontalPadding(context),
                LingferTokens.floatingNavClearance(context),
              ),
              children: <Widget>[
                Text(
                  LingferStrings.tabSettings,
                  style: LingferTokens.largeDisplayTitleStyle(palette),
                ),
                const SizedBox(height: LingferTokens.space24),
                if (showAccount) ...<Widget>[
                  const SettingsAccountCard(),
                  const SizedBox(height: LingferTokens.space16),
                  if (ref.watch(learningPilotProvider))
                    const SettingsLearningCard(),
                ],
                SettingsReadingPreferencesSection(
                  prefs: prefs,
                  onOpenLanguagePicker: () => _openLanguagePicker(context),
                ),
                if (prefs.readingLanguage.isEnglish) ...<Widget>[
                  const SizedBox(height: LingferTokens.space16),
                  SettingsVocabProfileCard(prefs: prefs),
                ],
                const SizedBox(height: LingferTokens.space16),
                SettingsThemeSection(currentKind: currentKind),
                const SizedBox(height: LingferTokens.space16),
                _SettingsFooterGroup(
                  pilot: ref.watch(learningPilotProvider),
                  palette: palette,
                  versionLabel: versionLabel,
                  onReplayOnboarding: () =>
                      context.push(LingferRoutes.onboarding),
                  onOpenPrivacyDetail: () => _openPrivacyDetail(context),
                  onVersionTap: kEnableDevAiChannel
                      ? () => _handleVersionBadgeTap(context)
                      : null,
                ),
                if (kDebugMode) ...<Widget>[
                  const SizedBox(height: LingferTokens.space16),
                  const _SettingsDebugToolsSection(),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SettingsFooterGroup extends StatelessWidget {
  const _SettingsFooterGroup({
    required this.pilot,
    required this.palette,
    required this.versionLabel,
    required this.onReplayOnboarding,
    required this.onOpenPrivacyDetail,
    this.onVersionTap,
  });

  final bool pilot;
  final LingferPalette palette;
  final String versionLabel;
  final VoidCallback onReplayOnboarding;
  final VoidCallback onOpenPrivacyDetail;
  final VoidCallback? onVersionTap;

  @override
  Widget build(BuildContext context) {
    return SettingsSectionSurface(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          GestureDetector(
            key: const Key('settings_replay_onboarding_row'),
            behavior: HitTestBehavior.opaque,
            onTap: onReplayOnboarding,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: LingferTokens.space16,
                vertical: 14,
              ),
              child: Row(
                children: <Widget>[
                  Icon(CupertinoIcons.sparkles, size: 17, color: palette.brand),
                  const SizedBox(width: LingferTokens.space12),
                  Expanded(
                    child: Text(
                      LingferStrings.replayOnboarding,
                      style: TextStyle(
                        color: palette.ink,
                        fontSize: LingferTokens.fontSizeBody - 1,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  Icon(
                    CupertinoIcons.chevron_right,
                    size: 16,
                    color: palette.inkSecondary,
                  ),
                ],
              ),
            ),
          ),
          Container(height: 1, color: palette.divider),
          GestureDetector(
            key: const Key('settings_privacy_about_row'),
            behavior: HitTestBehavior.opaque,
            onTap: onOpenPrivacyDetail,
            child: Padding(
              padding: const EdgeInsets.all(LingferTokens.space16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: LingferTokens.space8,
                    runSpacing: LingferTokens.space4,
                    children: <Widget>[
                      Text(
                        LingferStrings.privacyAndAbout,
                        style: TextStyle(
                          color: palette.ink,
                          fontSize: LingferTokens.fontSizeCardTitle,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: onVersionTap,
                        child: Text(
                          versionLabel,
                          key: const Key('settings_version_badge_label'),
                          style: TextStyle(
                            color: palette.inkSecondary,
                            fontSize: LingferTokens.fontSizeCaption,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: LingferTokens.space8),
                  Text(
                    pilot
                        ? '原书保存在本机。登录、学习同步和在线释义可分别使用，登录不会自动上传学习记录。'
                        : LingferStrings.privacySummary,
                    style: TextStyle(
                      color: palette.inkSecondary,
                      fontSize: LingferTokens.fontSizeCaption,
                      height: 1.48,
                    ),
                  ),
                  const SizedBox(height: LingferTokens.space8),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          LingferStrings.privacyViewDetailsAction,
                          style: TextStyle(
                            color: palette.brand,
                            fontSize: LingferTokens.fontSizeCaption,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: LingferTokens.space4),
                      Icon(
                        CupertinoIcons.chevron_right,
                        size: 14,
                        color: palette.brand,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsDebugToolsSection extends StatelessWidget {
  const _SettingsDebugToolsSection();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        LingferSecondaryButton(
          label: LingferStrings.debugComponentGallery,
          icon: CupertinoIcons.paintbrush,
          onPressed: () => context.push(LingferRoutes.debugComponents),
        ),
        const SizedBox(height: LingferTokens.space12),
        ValueListenableBuilder<bool>(
          valueListenable: debugPdfLayoutOverlayNotifier,
          builder: (_, enabled, _) => LingferSecondaryButton(
            label: enabled
                ? '${LingferStrings.pdfDebugOverlayToggle}：开'
                : '${LingferStrings.pdfDebugOverlayToggle}：关',
            icon: CupertinoIcons.rectangle_split_3x1,
            onPressed: () {
              debugPdfLayoutOverlayNotifier.value = !enabled;
            },
          ),
        ),
        const SizedBox(height: LingferTokens.space12),
        ValueListenableBuilder<bool>(
          valueListenable: debugGlossMetricsOverlayNotifier,
          builder: (_, enabled, _) => LingferSecondaryButton(
            label: enabled
                ? '${LingferStrings.glossDebugOverlayToggle}：开'
                : '${LingferStrings.glossDebugOverlayToggle}：关',
            icon: CupertinoIcons.textformat_abc_dottedunderline,
            onPressed: () {
              debugGlossMetricsOverlayNotifier.value = !enabled;
            },
          ),
        ),
        const SizedBox(height: LingferTokens.space12),
        LingferSecondaryButton(
          label: '配置 DeepSeek 调试密钥（Debug）',
          icon: CupertinoIcons.lock_shield,
          onPressed: () => LingferBottomSheetShell.show<void>(
            context: context,
            useRootNavigator: true,
            builder: (_) => const DevAiConfigSheet(),
          ),
        ),
      ],
    );
  }
}
