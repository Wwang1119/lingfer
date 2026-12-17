import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../data/reading_prefs.dart';
import 'settings_interactive_sample.dart';
import 'settings_language_sheet.dart';
import 'settings_option_controls.dart';

export 'settings_option_controls.dart'
    show SettingsAdaptiveOptionBar, SettingsSectionSurface;

/// Unified R3 Reading Preferences section:
/// `原文语言　英语 ›`, English-only `词汇等级`, `注释密度 (少/适中/多)`,
/// `默认阅读模式`, `阅读字号`, one shared interactive sample, and near-action
/// network disclosure.
class SettingsReadingPreferencesSection extends ConsumerWidget {
  const SettingsReadingPreferencesSection({
    required this.prefs,
    required this.onOpenLanguagePicker,
    super.key,
  });

  final ReadingPrefs prefs;
  final VoidCallback onOpenLanguagePicker;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = LingferAppTheme.paletteOf(context);
    final notifier = ref.read(readingPrefsProvider.notifier);
    final isEnglish = prefs.readingLanguage.isEnglish;
    final modeKey = prefs.newBookDefaultMode ?? 'auto';

    return SettingsSectionSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SettingsSourceLanguageRow(
            currentLanguage: prefs.readingLanguage,
            palette: palette,
            onSelectLanguage: notifier.setReadingLanguage,
            onOpenFallbackPicker: onOpenLanguagePicker,
          ),
          const SizedBox(height: LingferTokens.space16),
          Container(height: 1, color: palette.divider),
          const SizedBox(height: LingferTokens.space16),
          if (isEnglish) ...<Widget>[
            _SettingLabelBlock(
              title: LingferStrings.myLevelSetting,
              subtitle: LingferStrings.myLevelSettingHint,
              palette: palette,
            ),
            const SizedBox(height: LingferTokens.space12),
            SettingsAdaptiveOptionBar<int>(
              key: const Key('settings_level_option_bar'),
              value: prefs.userLevel.clamp(2, 6),
              options: const <(int, String)>[
                (2, LingferStrings.levelGk),
                (3, LingferStrings.levelCet4),
                (4, LingferStrings.levelCet6),
                (5, LingferStrings.levelKy),
                (6, LingferStrings.levelToefl),
              ],
              onChanged: notifier.setUserLevel,
            ),
            const SizedBox(height: LingferTokens.space16),
            _SettingLabelBlock(
              title: LingferStrings.glossDensitySetting,
              palette: palette,
            ),
            const SizedBox(height: LingferTokens.space12),
            SettingsAdaptiveOptionBar<GlossDensity>(
              key: const Key('settings_density_option_bar'),
              value: prefs.glossDensity,
              options: const <(GlossDensity, String)>[
                (GlossDensity.low, LingferStrings.settingsDensityLow),
                (GlossDensity.medium, LingferStrings.settingsDensityMedium),
                (GlossDensity.high, LingferStrings.settingsDensityHigh),
              ],
              onChanged: notifier.setGlossDensity,
            ),
            const SizedBox(height: LingferTokens.space16),
            _SettingLabelBlock(
              title: LingferStrings.newBookDefaultModeLabel,
              subtitle: modeKey == 'auto' ? LingferStrings.modeAutoHint : null,
              palette: palette,
            ),
            const SizedBox(height: LingferTokens.space12),
            SettingsAdaptiveOptionBar<String>(
              key: const Key('settings_mode_option_bar'),
              value: modeKey,
              options: const <(String, String)>[
                ('auto', LingferStrings.modeAuto),
                ('study', LingferStrings.modeStudy),
                ('reading', LingferStrings.modeReading),
                ('parallel', LingferStrings.modeParallel),
              ],
              onChanged: (val) =>
                  notifier.setNewBookDefaultMode(val == 'auto' ? null : val),
            ),
            const SizedBox(height: LingferTokens.space16),
          ] else ...<Widget>[
            Text(
              prefs.readingLanguage.isChinese
                  ? LingferStrings.chineseSettingHint
                  : LingferStrings.nonEnglishSettingHint,
              style: TextStyle(
                color: palette.inkSecondary,
                fontSize: LingferTokens.fontSizeCaption,
                height: 1.45,
              ),
            ),
            const SizedBox(height: LingferTokens.space16),
          ],
          _SettingLabelBlock(
            title: LingferStrings.fontSizeLabel,
            palette: palette,
          ),
          const SizedBox(height: LingferTokens.space12),
          SettingsAdaptiveOptionBar<double>(
            key: const Key('settings_fontsize_option_bar'),
            value: prefs.readerFontSize,
            options: <(double, String)>[
              for (final size in LingferTokens.readerFontSizes)
                (size, '${size.toInt()}'),
            ],
            onChanged: notifier.setReaderFontSize,
          ),
          const SizedBox(height: LingferTokens.space16),
          SettingsInteractiveSample(prefs: prefs),
          const SizedBox(height: LingferTokens.space12),
          Text(
            LingferStrings.readingNetworkInlineNote,
            key: const Key('settings_near_action_network_note'),
            style: TextStyle(
              color: palette.inkSecondary,
              fontSize: LingferTokens.fontSizeCaption - 1,
              height: 1.48,
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingLabelBlock extends StatelessWidget {
  const _SettingLabelBlock({
    required this.title,
    required this.palette,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final LingferPalette palette;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          title,
          style: TextStyle(
            color: palette.ink,
            fontSize: LingferTokens.fontSizeCardTitle,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (subtitle != null) ...<Widget>[
          const SizedBox(height: LingferTokens.space4),
          Text(
            subtitle!,
            style: TextStyle(
              color: palette.inkSecondary,
              fontSize: LingferTokens.fontSizeCaption,
              height: 1.42,
            ),
          ),
        ],
      ],
    );
  }
}

/// Compact Appearance section (`浅色 / 米黄 / 深色`) for `SettingsScreen` (`R3`),
/// plus the switchable iOS bottom-bar comparison selector (`P2`) in dev/test builds.
class SettingsThemeSection extends ConsumerWidget {
  const SettingsThemeSection({required this.currentKind, super.key});

  final LingferThemeKind currentKind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = LingferAppTheme.paletteOf(context);
    final showIosBarSwitch =
        defaultTargetPlatform == TargetPlatform.iOS && kDebugMode;
    final iosBarMode = ref.watch(
      readingPrefsProvider.select((p) => p.iosBottomBarMode),
    );

    return SettingsSectionSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            LingferStrings.appearanceSectionTitle,
            style: TextStyle(
              color: palette.ink,
              fontSize: LingferTokens.fontSizeCardTitle,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: LingferTokens.space12),
          SettingsAdaptiveOptionBar<LingferThemeKind>(
            key: const Key('settings_theme_option_bar'),
            value: currentKind,
            options: const <(LingferThemeKind, String)>[
              (LingferThemeKind.light, LingferStrings.themeLight),
              (LingferThemeKind.sepia, LingferStrings.themeSepia),
              (LingferThemeKind.dark, LingferStrings.themeDark),
            ],
            onChanged: (next) =>
                ref.read(themeKindProvider.notifier).setTheme(next),
          ),
          if (showIosBarSwitch) ...<Widget>[
            const SizedBox(height: LingferTokens.space16),
            Text(
              LingferStrings.iosBottomBarPrototypeTitle,
              style: TextStyle(
                color: palette.ink,
                fontSize: LingferTokens.fontSizeCardTitle,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: LingferTokens.space12),
            SettingsAdaptiveOptionBar<IosBottomBarMode>(
              key: const Key('settings_ios_bottom_bar_mode_bar'),
              value: iosBarMode,
              options: const <(IosBottomBarMode, String)>[
                (
                  IosBottomBarMode.flutterCapsule,
                  LingferStrings.iosBottomBarFlutter,
                ),
                (
                  IosBottomBarMode.nativeGlass,
                  LingferStrings.iosBottomBarNativeGlass,
                ),
                (
                  IosBottomBarMode.systemTabBar,
                  LingferStrings.iosBottomBarSystemTab,
                ),
              ],
              onChanged: (mode) => ref
                  .read(readingPrefsProvider.notifier)
                  .setIosBottomBarMode(mode),
            ),
          ],
        ],
      ),
    );
  }
}

/// Standalone appearance + font-size card preserved for R1 component tests.
class SettingsAppearanceCard extends ConsumerWidget {
  const SettingsAppearanceCard({
    required this.currentKind,
    required this.prefs,
    super.key,
  });

  final LingferThemeKind currentKind;
  final ReadingPrefs prefs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = LingferAppTheme.paletteOf(context);
    return SettingsSectionSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            LingferStrings.themeLabel,
            style: TextStyle(
              color: palette.ink,
              fontSize: LingferTokens.fontSizeCardTitle,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: LingferTokens.space12),
          SettingsAdaptiveOptionBar<LingferThemeKind>(
            value: currentKind,
            options: const <(LingferThemeKind, String)>[
              (LingferThemeKind.light, LingferStrings.themeLight),
              (LingferThemeKind.sepia, LingferStrings.themeSepia),
              (LingferThemeKind.dark, LingferStrings.themeDark),
            ],
            onChanged: (next) =>
                ref.read(themeKindProvider.notifier).setTheme(next),
          ),
          const SizedBox(height: LingferTokens.space16),
          Text(
            LingferStrings.fontSizeLabel,
            style: TextStyle(
              color: palette.ink,
              fontSize: LingferTokens.fontSizeCardTitle,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: LingferTokens.space12),
          SettingsAdaptiveOptionBar<double>(
            value: prefs.readerFontSize,
            options: <(double, String)>[
              for (final size in LingferTokens.readerFontSizes)
                (size, '${size.toInt()}'),
            ],
            onChanged: (size) =>
                ref.read(readingPrefsProvider.notifier).setReaderFontSize(size),
          ),
          const SizedBox(height: LingferTokens.space16),
          ReadingFontSizePreview(prefs: prefs),
        ],
      ),
    );
  }
}

class ReadingFontSizePreview extends StatelessWidget {
  const ReadingFontSizePreview({required this.prefs, super.key});

  final ReadingPrefs prefs;

  @override
  Widget build(BuildContext context) {
    return SettingsInteractiveSample(
      prefs: prefs,
      sampleText: LingferStrings.settingsFontPreviewBody,
      showTapHint: false,
    );
  }
}
