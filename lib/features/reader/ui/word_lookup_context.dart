import 'package:flutter/cupertino.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../settings/data/reading_prefs.dart';

class WordLookupContextSenseSection extends StatelessWidget {
  const WordLookupContextSenseSection({
    required this.typography,
    this.aiContextSense,
    this.aiContextNote,
    this.isAiLoading = false,
    this.aiErrorText,
    this.onRetryAi,
    this.onCollapse,
    this.aiActionLabel = LingferStrings.retry,
    super.key,
  });

  final ReaderTypographyScale typography;
  final String? aiContextSense, aiContextNote, aiErrorText;
  final bool isAiLoading;
  final VoidCallback? onRetryAi, onCollapse;
  final String aiActionLabel;

  bool get _ready => aiContextSense != null && aiContextSense!.isNotEmpty;

  Widget _header(LingferPalette palette) {
    final label = Text(
      LingferStrings.senseInContextLabel,
      style: TextStyle(
        color: palette.inkSecondary,
        fontSize: LingferTokens.fontSizeCaption,
        fontWeight: FontWeight.w600,
      ),
    );
    final source = Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: palette.divider),
      ),
      child: Text(
        LingferStrings.senseSourceAi,
        style: TextStyle(
          color: palette.inkSecondary,
          fontSize: LingferTokens.fontSizeCaption - 2,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
    final labels = Wrap(
      spacing: LingferTokens.space8,
      runSpacing: LingferTokens.space4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [label, if (_ready) source],
    );
    if (onCollapse == null) return labels;
    return Semantics(
      button: true,
      expanded: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onCollapse,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: LingferTokens.minTouchTarget,
          ),
          child: Row(
            children: [
              Expanded(child: labels),
              const SizedBox(width: LingferTokens.space4),
              Icon(
                CupertinoIcons.chevron_up,
                size: 14,
                color: palette.inkSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fallback(LingferPalette palette) {
    final message = Text(
      aiErrorText ?? LingferStrings.contextSenseUnavailable,
      key: const Key('word_lookup_context_fallback'),
      style: TextStyle(
        color: palette.inkSecondary,
        fontSize: typography.secondarySenseFontSize,
        height: 1.45,
      ),
    );
    if (onRetryAi == null) return message;
    final action = CupertinoButton(
      key: const Key('word_lookup_ai_retry'),
      padding: const EdgeInsets.symmetric(horizontal: LingferTokens.space8),
      minimumSize: const Size.square(LingferTokens.minTouchTarget),
      onPressed: onRetryAi,
      child: Text(
        aiActionLabel,
        style: TextStyle(
          color: palette.brand,
          fontSize: LingferTokens.fontSizeCaption,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final size = MediaQuery.textScalerOf(
          context,
        ).scale(typography.secondarySenseFontSize);
        if (box.maxWidth < size * 17) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              message,
              Align(alignment: Alignment.centerRight, child: action),
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: message),
            const SizedBox(width: LingferTokens.space8),
            action,
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return Container(
      padding: const EdgeInsets.all(LingferTokens.space12),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(LingferTokens.cardRadius),
        border: Border.all(color: palette.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _header(palette),
          const SizedBox(height: LingferTokens.space8),
          if (_ready) ...<Widget>[
            Text(
              aiContextSense!,
              key: const Key('word_lookup_context_sense'),
              style: TextStyle(
                color: palette.ink,
                fontSize: typography.primarySenseFontSize,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
            if (aiContextNote != null && aiContextNote!.isNotEmpty) ...<Widget>[
              const SizedBox(height: LingferTokens.space4),
              Text(
                aiContextNote!,
                key: const Key('word_lookup_context_note'),
                style: TextStyle(
                  color: palette.inkSecondary,
                  fontSize: typography.secondarySenseFontSize,
                  height: 1.45,
                ),
              ),
            ],
          ] else if (isAiLoading)
            Semantics(
              liveRegion: true,
              label: LingferLookupStrings.loading,
              child: Container(
                key: const Key('word_lookup_ai_loading'),
                height: LingferTokens.space16,
                width: 160,
                decoration: BoxDecoration(
                  color: palette.divider,
                  borderRadius: BorderRadius.circular(LingferTokens.space4),
                ),
              ),
            )
          else
            _fallback(palette),
        ],
      ),
    );
  }
}
