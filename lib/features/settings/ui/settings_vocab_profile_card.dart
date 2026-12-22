import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../vocab/data/vocab_service.dart';
import '../data/reading_prefs.dart';
import 'settings_option_controls.dart';

/// English-only personalization & local vocabulary archive section (`L2`):
/// - Preserves original level-based grading by default for existing users;
/// - Visible switch `按学习记录调整词注` explaining the exact consequence when ON vs OFF;
/// - `重置个性化统计` action disclosing impact before clearing lookup/lapse stats
///   while preserving saved vocab, contexts, review progress, and `known_words`.
class SettingsVocabProfileCard extends ConsumerStatefulWidget {
  const SettingsVocabProfileCard({required this.prefs, super.key});

  final ReadingPrefs prefs;

  @override
  ConsumerState<SettingsVocabProfileCard> createState() =>
      _SettingsVocabProfileCardState();
}

class _SettingsVocabProfileCardState
    extends ConsumerState<SettingsVocabProfileCard> {
  String? _resetNotice;

  Future<void> _openResetConfirmation(BuildContext context) async {
    final confirmed = await LingferBottomSheetShell.show<bool>(
      context: context,
      useRootNavigator: true,
      builder: (_) => const ResetPersonalStatsConfirmSheet(),
    );
    if (confirmed == true && mounted) {
      await ref.read(vocabServiceProvider).resetPersonalizationStats();
      HapticFeedback.mediumImpact();
      if (mounted) {
        setState(
          () => _resetNotice = LingferProfileStrings.resetPersonalStatsDoneToast,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final enabled = widget.prefs.adaptiveGlossEnabled;

    return SettingsSectionSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Expanded(
                child: Text(
                  LingferProfileStrings.adaptiveGlossSettingTitle,
                  style: TextStyle(
                    color: palette.ink,
                    fontSize: LingferTokens.fontSizeCardTitle,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: LingferTokens.space12),
              CupertinoSwitch(
                key: const Key('settings_adaptive_gloss_switch'),
                value: enabled,
                activeTrackColor: palette.brand,
                onChanged: (next) {
                  HapticFeedback.selectionClick();
                  setState(() => _resetNotice = null);
                  ref
                      .read(readingPrefsProvider.notifier)
                      .setAdaptiveGlossEnabled(next);
                },
              ),
            ],
          ),
          const SizedBox(height: LingferTokens.space8),
          Text(
            enabled
                ? LingferProfileStrings.adaptiveGlossOnHint
                : LingferProfileStrings.adaptiveGlossOffHint,
            key: const Key('settings_adaptive_gloss_consequence'),
            style: TextStyle(
              color: palette.inkSecondary,
              fontSize: LingferTokens.fontSizeCaption,
              height: 1.45,
            ),
          ),
          const SizedBox(height: LingferTokens.space16),
          Container(height: 1, color: palette.divider),
          const SizedBox(height: LingferTokens.space12),
          GestureDetector(
            key: const Key('settings_reset_personal_stats_row'),
            behavior: HitTestBehavior.opaque,
            onTap: () => _openResetConfirmation(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: <Widget>[
                  Icon(
                    CupertinoIcons.arrow_counterclockwise,
                    size: 16,
                    color: palette.inkSecondary,
                  ),
                  const SizedBox(width: LingferTokens.space8),
                  Expanded(
                    child: Text(
                      LingferProfileStrings.resetPersonalStatsAction,
                      style: TextStyle(
                        color: palette.ink,
                        fontSize: LingferTokens.fontSizeBody - 1,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  Icon(
                    CupertinoIcons.chevron_right,
                    size: 15,
                    color: palette.inkSecondary,
                  ),
                ],
              ),
            ),
          ),
          if (_resetNotice != null) ...<Widget>[
            const SizedBox(height: LingferTokens.space8),
            Text(
              _resetNotice!,
              key: const Key('settings_reset_personal_stats_notice'),
              style: TextStyle(
                color: palette.brand,
                fontSize: LingferTokens.fontSizeCaption - 0.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Confirmation sheet disclosing exact scope before resetting personalization
/// statistics (`L2`: `重置个性化统计前说明影响，保留收藏和复习进度`).
class ResetPersonalStatsConfirmSheet extends StatelessWidget {
  const ResetPersonalStatsConfirmSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return LingferBottomSheetShell(
      title: LingferProfileStrings.resetPersonalStatsSheetTitle,
      maxHeightFactor: 0.78,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              LingferProfileStrings.resetPersonalStatsImpactDesc,
              style: TextStyle(
                color: palette.inkSecondary,
                fontSize: LingferTokens.fontSizeBody - 1,
                height: 1.5,
              ),
            ),
            const SizedBox(height: LingferTokens.space24),
            LingferPrimaryButton(
              key: const Key('confirm_reset_personal_stats_button'),
              label: LingferProfileStrings.confirmResetPersonalStats,
              onPressed: () => Navigator.of(context).pop(true),
            ),
            const SizedBox(height: LingferTokens.space12),
            LingferSecondaryButton(
              key: const Key('cancel_reset_personal_stats_button'),
              label: LingferStrings.cancel,
              onPressed: () => Navigator.of(context).pop(false),
            ),
          ],
        ),
      ),
    );
  }
}
