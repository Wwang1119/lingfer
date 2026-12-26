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

enum _ResetStage { ready, confirming, writing }

class _SettingsVocabProfileCardState
    extends ConsumerState<SettingsVocabProfileCard> {
  String? _resetNotice;
  _ResetStage _stage = _ResetStage.ready;

  Future<void> _openResetConfirmation() async {
    if (_stage != _ResetStage.ready) return;
    final service = ref.read(vocabServiceProvider);
    final dao = service.vocabDao;
    setState(() {
      _stage = _ResetStage.confirming;
      _resetNotice = null;
    });
    String? notice;
    try {
      final confirmed = await LingferBottomSheetShell.show<bool>(
        context: context,
        useRootNavigator: true,
        builder: (_) => ResetPersonalStatsConfirmSheet(
          syncAvailable: service.supportsLearningSync,
        ),
      );
      if (!mounted || confirmed != true) return;
      if (!identical(ref.read(vocabServiceProvider).vocabDao, dao)) {
        notice = LingferProfileStrings.resetPersonalStatsScopeChanged;
        return;
      }
      setState(() => _stage = _ResetStage.writing);
      await service.resetPersonalizationStats();
      if (mounted && identical(ref.read(vocabServiceProvider).vocabDao, dao)) {
        notice = LingferProfileStrings.resetPersonalStatsDoneToast;
        HapticFeedback.mediumImpact();
      }
    } catch (_) {
      if (mounted && identical(ref.read(vocabServiceProvider).vocabDao, dao)) {
        notice = LingferProfileStrings.resetPersonalStatsFailure;
      }
    } finally {
      if (mounted) {
        setState(() {
          _stage = _ResetStage.ready;
          _resetNotice = notice;
        });
      }
    }
  }

  void _setAdaptive(bool next) {
    HapticFeedback.selectionClick();
    setState(() => _resetNotice = null);
    ref.read(readingPrefsProvider.notifier).setAdaptiveGlossEnabled(next);
  }

  Widget _adaptiveSwitch(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return MergeSemantics(
      child: GestureDetector(
        excludeFromSemantics: true,
        behavior: HitTestBehavior.opaque,
        onTap: () => _setAdaptive(!widget.prefs.adaptiveGlossEnabled),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: LingferTokens.minTouchTarget,
          ),
          child: Row(
            children: [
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
                value: widget.prefs.adaptiveGlossEnabled,
                activeTrackColor: palette.brand,
                onChanged: _setAdaptive,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _resetRow(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return CupertinoButton(
      key: const Key('settings_reset_personal_stats_row'),
      minimumSize: const Size.square(LingferTokens.minTouchTarget),
      padding: EdgeInsets.zero,
      onPressed: _stage == _ResetStage.ready ? _openResetConfirmation : null,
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
          if (_stage == _ResetStage.writing)
            const CupertinoActivityIndicator()
          else
            Icon(
              CupertinoIcons.chevron_right,
              size: 15,
              color: palette.inkSecondary,
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final enabled = widget.prefs.adaptiveGlossEnabled;
    if (_resetNotice != null) {
      ref.listen(vocabServiceProvider.select((v) => v.vocabDao), (_, _) {
        setState(() => _resetNotice = null);
      });
    }

    return SettingsSectionSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _adaptiveSwitch(context),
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
          _resetRow(context),
          if (_resetNotice != null) ...<Widget>[
            const SizedBox(height: LingferTokens.space8),
            Semantics(
              liveRegion: true,
              child: Text(
                _resetNotice!,
                key: const Key('settings_reset_personal_stats_notice'),
                style: TextStyle(
                  color:
                      _resetNotice ==
                          LingferProfileStrings.resetPersonalStatsFailure
                      ? palette.danger
                      : palette.brand,
                  fontSize: LingferTokens.fontSizeCaption,
                  fontWeight: FontWeight.w600,
                ),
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
  const ResetPersonalStatsConfirmSheet({this.syncAvailable = false, super.key});
  final bool syncAvailable;

  void _finish(BuildContext context, bool approved) {
    if (ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop(approved);
    }
  }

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
              syncAvailable
                  ? '${LingferProfileStrings.resetPersonalStatsImpactDesc}\n\n${LingferProfileStrings.resetPersonalStatsSynced}'
                  : LingferProfileStrings.resetPersonalStatsImpactDesc,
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
              onPressed: () => _finish(context, true),
            ),
            const SizedBox(height: LingferTokens.space12),
            LingferSecondaryButton(
              key: const Key('cancel_reset_personal_stats_button'),
              label: LingferStrings.cancel,
              onPressed: () => _finish(context, false),
            ),
          ],
        ),
      ),
    );
  }
}
