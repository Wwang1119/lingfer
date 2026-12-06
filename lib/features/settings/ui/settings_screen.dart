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
import '../../../shared/widgets/widgets.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../data/reading_prefs.dart';
import '../data/usage_stats_service.dart';
import 'dev_ai_config_sheet.dart';

/// Complete Settings screen (`Section 5` + `T5.1` + `T6.3`):
/// vocabulary level, gloss density, theme, font size, onboarding replay,
/// local JSON usage stats export, and privacy summary.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _showExportedStats(BuildContext context, WidgetRef ref) async {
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
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = LingferAppTheme.paletteOf(context);
    final currentKind = ref.watch(themeKindProvider);
    final prefs = ref.watch(readingPrefsProvider);

    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(LingferTokens.space24),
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
            LingferSurfaceCard(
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
                        ref
                            .read(readingPrefsProvider.notifier)
                            .setUserLevel(lvl);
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
                        ref
                            .read(readingPrefsProvider.notifier)
                            .setGlossDensity(d);
                      }
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: LingferTokens.space16),
            LingferSurfaceCard(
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
            ),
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
              onPressed: () => _showExportedStats(context, ref),
            ),
            const SizedBox(height: LingferTokens.space16),
            LingferSurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    LingferStrings.privacyAndAbout,
                    style: TextStyle(
                      color: palette.ink,
                      fontSize: LingferTokens.fontSizeCardTitle,
                      fontWeight: FontWeight.w600,
                    ),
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
