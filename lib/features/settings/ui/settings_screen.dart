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
import '../../../shared/widgets/widgets.dart';
import '../../auth/ui/settings_account_card.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../../reader/ui/gloss_foreground_painter.dart';
import '../../reader/ui/pdf_pure_marks_painter.dart';
import '../data/reading_prefs.dart';
import 'dev_ai_config_sheet.dart';
import 'settings_cards.dart';

/// Complete Settings screen (`Section 5` + `T5.1` + `Phase E` + `V2.6.2`):
/// reading source language, vocabulary level (with clear threshold caption),
/// gloss density, theme, font size, onboarding replay, privacy summary, and 7-tap developer entry.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  int _versionTapCount = 0;

  void _handleAboutTap(BuildContext context) {
    if (!kEnableDevAiChannel) return;
    _versionTapCount += 1;
    if (_versionTapCount >= 7) {
      _versionTapCount = 0;
      LingferBottomSheetShell.show<void>(
        context: context,
        builder: (_) => const DevAiConfigSheet(),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final currentKind = ref.watch(themeKindProvider);
    final prefs = ref.watch(readingPrefsProvider);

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
          padding: EdgeInsets.fromLTRB(
            LingferTokens.space24,
            LingferTokens.space24,
            LingferTokens.space24,
            LingferTokens.floatingNavClearance(context),
          ),
          children: <Widget>[
            Text(
              LingferStrings.tabSettings,
              style: TextStyle(
                color: palette.ink,
                fontSize: LingferTokens.fontSizeLargeTitle,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: LingferTokens.space24),
            const SettingsAccountCard(),
            const SizedBox(height: LingferTokens.space16),
            _ReadingLevelCard(prefs: prefs),
            const SizedBox(height: LingferTokens.space16),
            SettingsAppearanceCard(currentKind: currentKind, prefs: prefs),
            const SizedBox(height: LingferTokens.space16),
            LingferSecondaryButton(
              label: LingferStrings.replayOnboarding,
              icon: CupertinoIcons.sparkles,
              onPressed: () => context.push(LingferRoutes.onboarding),
            ),
            const SizedBox(height: LingferTokens.space16),
            LingferSurfaceCard(
              onTap:
                  kEnableDevAiChannel ? () => _handleAboutTap(context) : null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text(
                        LingferStrings.privacyAndAbout,
                        style: TextStyle(
                          color: palette.ink,
                          fontSize: LingferTokens.fontSizeCardTitle,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        'v2.7.1',
                        style: TextStyle(
                          color: palette.inkSecondary,
                          fontSize: LingferTokens.fontSizeCaption,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: LingferTokens.space8),
                  Text(
                    LingferStrings.privacySummary,
                    style: TextStyle(
                      color: palette.inkSecondary,
                      fontSize: LingferTokens.fontSizeCaption,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
            if (kDebugMode) ...<Widget>[
              const SizedBox(height: LingferTokens.space16),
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
                  builder: (_) => const DevAiConfigSheet(),
                ),
              ),
            ],
          ],
        ),
          ),
        ),
      ),
    );
  }
}

class _ReadingLevelCard extends ConsumerWidget {
  const _ReadingLevelCard({required this.prefs});

  final ReadingPrefs prefs;

  static const List<(ReadingLanguage, String)> _langOptions =
      <(ReadingLanguage, String)>[
    (ReadingLanguage.english, LingferStrings.langEnglish),
    (ReadingLanguage.japanese, LingferStrings.langJapanese),
    (ReadingLanguage.european, LingferStrings.langEuropean),
    (ReadingLanguage.chinese, LingferStrings.langChinese),
    (ReadingLanguage.other, LingferStrings.langOther),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = LingferAppTheme.paletteOf(context);
    return LingferSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            LingferStrings.readingLanguageSetting,
            style: TextStyle(
              color: palette.ink,
              fontSize: LingferTokens.fontSizeCardTitle,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: LingferTokens.space12),
          Wrap(
            spacing: LingferTokens.space8,
            runSpacing: LingferTokens.space8,
            children: <Widget>[
              for (final (lang, label) in _langOptions)
                LanguageChoicePill(
                  label: label,
                  selected: prefs.readingLanguage == lang,
                  palette: palette,
                  onTap: () => ref
                      .read(readingPrefsProvider.notifier)
                      .setReadingLanguage(lang),
                ),
            ],
          ),
          if (prefs.readingLanguage.isEnglish) ...<Widget>[
            const SizedBox(height: LingferTokens.space16),
            Container(height: 1, color: palette.divider),
            const SizedBox(height: LingferTokens.space16),
            Text(
              LingferStrings.myLevelSetting,
              style: TextStyle(
                color: palette.ink,
                fontSize: LingferTokens.fontSizeCardTitle,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: LingferTokens.space4),
            Text(
              LingferStrings.myLevelSettingHint,
              style: TextStyle(
                color: palette.inkSecondary,
                fontSize: LingferTokens.fontSizeCaption,
                height: 1.45,
              ),
            ),
            const SizedBox(height: LingferTokens.space12),
            CupertinoSlidingSegmentedControl<int>(
              groupValue: prefs.userLevel.clamp(2, 6),
              children: const <int, Widget>{
                2: Text(LingferStrings.levelGk),
                3: Text(LingferStrings.levelCet4),
                4: Text(LingferStrings.levelCet6),
                5: Text(LingferStrings.levelKy),
                6: Text(LingferStrings.levelToefl),
              },
              onValueChanged: (lvl) {
                if (lvl != null) {
                  ref.read(readingPrefsProvider.notifier).setUserLevel(lvl);
                }
              },
            ),
            const SizedBox(height: LingferTokens.space16),
            Text(
              LingferStrings.glossDensitySetting,
              style: TextStyle(
                color: palette.ink,
                fontSize: LingferTokens.fontSizeCardTitle,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: LingferTokens.space12),
            CupertinoSlidingSegmentedControl<GlossDensity>(
              groupValue: prefs.glossDensity,
              children: const <GlossDensity, Widget>{
                GlossDensity.low: Text(LingferStrings.densityLow),
                GlossDensity.medium: Text(LingferStrings.densityMedium),
                GlossDensity.high: Text(LingferStrings.densityHigh),
              },
              onValueChanged: (d) {
                if (d != null) {
                  ref.read(readingPrefsProvider.notifier).setGlossDensity(d);
                }
              },
            ),
            const SizedBox(height: LingferTokens.space8),
            AnimatedSettingFootnote(
              text: LingferStrings.glossDensityHint(prefs.glossDensity.name),
              palette: palette,
            ),
            const SizedBox(height: LingferTokens.space12),
            Text(
              LingferStrings.newBookDefaultModeLabel,
              style: TextStyle(
                color: palette.ink,
                fontSize: LingferTokens.fontSizeCardTitle,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: LingferTokens.space12),
            CupertinoSlidingSegmentedControl<String>(
              groupValue: prefs.newBookDefaultMode ?? 'auto',
              children: const <String, Widget>{
                'auto': Text(LingferStrings.modeAuto),
                'study': Text(LingferStrings.modeStudy),
                'reading': Text(LingferStrings.modeReading),
                'parallel': Text(LingferStrings.modeParallel),
              },
              onValueChanged: (val) {
                if (val != null) {
                  ref
                      .read(readingPrefsProvider.notifier)
                      .setNewBookDefaultMode(val == 'auto' ? null : val);
                }
              },
            ),
            const SizedBox(height: LingferTokens.space8),
            AnimatedSettingFootnote(
              text: LingferStrings.readingModeHint(
                prefs.newBookDefaultMode ?? 'auto',
              ),
              palette: palette,
            ),
          ] else ...<Widget>[
            const SizedBox(height: LingferTokens.space12),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: LingferTokens.space12,
                vertical: LingferTokens.space8,
              ),
              decoration: BoxDecoration(
                color: palette.background,
                borderRadius: BorderRadius.circular(LingferTokens.space8),
                border: Border.all(color: palette.divider),
              ),
              child: Text(
                prefs.readingLanguage.isChinese
                    ? LingferStrings.chineseSettingHint
                    : LingferStrings.nonEnglishSettingHint,
                style: TextStyle(
                  color: palette.inkSecondary,
                  fontSize: LingferTokens.fontSizeCaption,
                  height: 1.45,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
