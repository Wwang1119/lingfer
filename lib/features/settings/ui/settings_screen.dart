import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/ai/ai_dev_channel.dart';
import '../../../shared/widgets/widgets.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../../reader/ui/pdf_pure_marks_painter.dart';
import '../data/reading_prefs.dart';
import '../data/usage_stats_service.dart';
import 'dev_ai_config_sheet.dart';

/// Complete Settings screen (`Section 5` + `T5.1` + `T6.3` + `Phase E`):
/// vocabulary level, gloss density, theme, font size, onboarding replay,
/// local JSON usage stats export, privacy summary, and 7-tap developer entry.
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

  Future<void> _showExportedStats(BuildContext context) async {
    final prefs = ref.read(readingPrefsProvider);
    final jsonStr =
        await ref.read(usageStatsServiceProvider).exportStatsJson(prefs);
    if (!context.mounted) {
      return;
    }
    await LingferBottomSheetShell.show<void>(
      context: context,
      builder: (sheetCtx) {
        final palette = LingferAppTheme.paletteOf(sheetCtx);
        return LingferBottomSheetShell(
          title: LingferStrings.exportUsageStats,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                child: SingleChildScrollView(
                  child: Text(
                    jsonStr,
                    style: TextStyle(
                      color: palette.ink,
                      fontSize: LingferTokens.fontSizeCaption,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: LingferTokens.space12),
              LingferPrimaryButton(
                label: '复制统计 JSON',
                icon: CupertinoIcons.doc_on_doc,
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: jsonStr));
                  if (sheetCtx.mounted) {
                    Navigator.of(sheetCtx).pop();
                  }
                },
              ),
            ],
          ),
        );
      },
    );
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
            _ReadingLevelCard(prefs: prefs),
            const SizedBox(height: LingferTokens.space16),
            _AppearanceCard(currentKind: currentKind, prefs: prefs),
            const SizedBox(height: LingferTokens.space16),
            LingferSecondaryButton(
              label: LingferStrings.replayOnboarding,
              icon: CupertinoIcons.sparkles,
              onPressed: () => context.push(LingferRoutes.onboarding),
            ),
            const SizedBox(height: LingferTokens.space12),
            LingferSecondaryButton(
              label: LingferStrings.exportUsageStats,
              icon: CupertinoIcons.chart_bar_square,
              onPressed: () => _showExportedStats(context),
            ),
            const SizedBox(height: LingferTokens.space16),
            LingferSurfaceCard(
              onTap: kEnableDevAiChannel ? () => _handleAboutTap(context) : null,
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
                        'v2.6.0',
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
    );
  }
}

class _ReadingLevelCard extends ConsumerWidget {
  const _ReadingLevelCard({required this.prefs});

  final ReadingPrefs prefs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = LingferAppTheme.paletteOf(context);
    return LingferSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            LingferStrings.myLevelSetting,
            style: TextStyle(
              color: palette.ink,
              fontSize: LingferTokens.fontSizeCardTitle,
              fontWeight: FontWeight.w600,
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
          const SizedBox(height: LingferTokens.space16),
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
        ],
      ),
    );
  }
}

class _AppearanceCard extends ConsumerWidget {
  const _AppearanceCard({required this.currentKind, required this.prefs});

  final LingferThemeKind currentKind;
  final ReadingPrefs prefs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = LingferAppTheme.paletteOf(context);
    return LingferSurfaceCard(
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
          CupertinoSlidingSegmentedControl<LingferThemeKind>(
            groupValue: currentKind,
            children: const <LingferThemeKind, Widget>{
              LingferThemeKind.light: Text(LingferStrings.themeLight),
              LingferThemeKind.sepia: Text(LingferStrings.themeSepia),
              LingferThemeKind.dark: Text(LingferStrings.themeDark),
            },
            onValueChanged: (value) {
              if (value != null) {
                ref.read(themeKindProvider.notifier).setTheme(value);
              }
            },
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
          CupertinoSlidingSegmentedControl<double>(
            groupValue: prefs.readerFontSize,
            children: <double, Widget>{
              for (final size in LingferTokens.readerFontSizes)
                size: Text('${size.toInt()}'),
            },
            onValueChanged: (size) {
              if (size != null) {
                ref
                    .read(readingPrefsProvider.notifier)
                    .setReaderFontSize(size);
              }
            },
          ),
        ],
      ),
    );
  }
}
