import 'package:flutter/widgets.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../reader/ui/reader_body_style.dart';
import '../data/reading_prefs.dart';

class SettingsExampleFrame extends StatelessWidget {
  const SettingsExampleFrame({required this.children, super.key});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return Container(
      key: const Key('settings_font_size_preview'),
      padding: const EdgeInsets.all(LingferTokens.space16),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(LingferTokens.space12),
        border: Border.all(color: palette.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

/// Original examples bundled with the app. Selecting a language never starts
/// a translation request or records a vocabulary lookup.
class SettingsLanguageExample extends StatelessWidget {
  const SettingsLanguageExample({required this.prefs, super.key});
  final ReadingPrefs prefs;

  @override
  Widget build(BuildContext context) {
    final sample = switch (prefs.readingLanguage) {
      ReadingLanguage.japanese => LingferLanguageStrings.japanese,
      ReadingLanguage.european => LingferLanguageStrings.european,
      ReadingLanguage.chinese => LingferLanguageStrings.chinese,
      ReadingLanguage.other => LingferLanguageStrings.other,
      ReadingLanguage.english => null,
    };
    if (sample == null) return const SizedBox.shrink();
    final palette = LingferAppTheme.paletteOf(context);
    final scale = prefs.typographyScale;
    return SettingsExampleFrame(
      children: [
        Text(
          sample.label,
          style: TextStyle(
            color: palette.brand,
            fontWeight: FontWeight.w600,
            fontSize: LingferTokens.fontSizeCaption,
          ),
        ),
        const SizedBox(height: LingferTokens.space8),
        Text(
          sample.body,
          key: const Key('language-preview-original'),
          style: readerBodyStyle(
            context,
            fontSize: scale.bodyFontSize,
            glossed: false,
            lineSpacingDelta: prefs.lineSpacingDelta,
          ).copyWith(fontFamilyFallback: LingferTokens.mixedTextFallback),
        ),
        SettingsTranslationPreview(
          text: sample.translation,
          fontSize: scale.translationFontSize,
        ),
      ],
    );
  }
}

class SettingsTranslationPreview extends StatelessWidget {
  const SettingsTranslationPreview({
    required this.text,
    required this.fontSize,
    super.key,
  });
  final String text;
  final double fontSize;
  @override
  Widget build(BuildContext context) {
    final p = LingferAppTheme.paletteOf(context);
    return Container(
      margin: const EdgeInsets.only(top: LingferTokens.space12),
      padding: const EdgeInsetsDirectional.only(start: LingferTokens.space12),
      decoration: BoxDecoration(
        border: BorderDirectional(
          start: BorderSide(color: p.gloss.withValues(alpha: .45), width: 2.5),
        ),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: p.inkSecondary,
          fontSize: fontSize,
          height: 1.55,
        ),
      ),
    );
  }
}
