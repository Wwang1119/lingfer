import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../lexicon/data/lexicon_repository.dart';
import '../../lexicon/domain/gloss_selector.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../../reader/ui/glossed_paragraph_text.dart';
import '../data/reading_prefs.dart';

final InMemoryLexiconDataSource _kSettingsPreviewLexicon =
    InMemoryLexiconDataSource(
  entries: const <String, LexiconEntry>{
    'statistically': LexiconEntry(
      word: 'statistically',
      phonetic: 'stəˈtɪstɪkli',
      level: 5,
      frq: 5400,
      shortZh: '统计上',
      fullZh: 'adv. 统计上地',
    ),
    'significant': LexiconEntry(
      word: 'significant',
      phonetic: 'sɪɡˈnɪfɪkənt',
      level: 5,
      frq: 1120,
      shortZh: '显著的',
      fullZh: 'adj. 统计显著的；重要的',
    ),
  },
  forms: const <String, String>{
    'trials': 'trial',
  },
);

class AnimatedSettingFootnote extends StatelessWidget {
  const AnimatedSettingFootnote({
    required this.text,
    required this.palette,
    super.key,
  });

  final String text;
  final LingferPalette palette;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 34),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 180),
        layoutBuilder: (currentChild, previousChildren) => Stack(
          alignment: Alignment.topLeft,
          children: <Widget>[
            ...previousChildren,
            ?currentChild,
          ],
        ),
        child: Text(
          text,
          key: ValueKey<String>(text),
          style: TextStyle(
            color: palette.inkSecondary,
            fontSize: LingferTokens.fontSizeCaption,
            height: 1.45,
          ),
        ),
      ),
    );
  }
}

class LanguageChoicePill extends StatelessWidget {
  const LanguageChoicePill({
    required this.label,
    required this.selected,
    required this.palette,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final LingferPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: LingferTokens.animationDuration,
        curve: LingferTokens.animationCurve,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? palette.brand : palette.background,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? palette.brand : palette.divider,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? palette.onBrand : palette.ink,
            fontSize: LingferTokens.fontSizeCaption + 1,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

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
          const SizedBox(height: LingferTokens.space16),
          ReadingFontSizePreview(prefs: prefs),
        ],
      ),
    );
  }
}

/// Offline preview inside Settings showing live body text, inline Chinese gloss,
/// derived word-card primary meaning, and example sentence (`R1`).
class ReadingFontSizePreview extends StatelessWidget {
  const ReadingFontSizePreview({required this.prefs, super.key});

  final ReadingPrefs prefs;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final scale = prefs.typographyScale;
    final isEnglish = prefs.readingLanguage.isEnglish;
    final glosses = isEnglish
        ? selectGlosses(
            paragraph: LingferStrings.settingsFontPreviewBody,
            userLevel: 3,
            density: GlossDensity.high,
            glossEnabled: prefs.glossEnabled,
            knownLemmas: const <String>{},
            vocabLemmas: const <String>{},
            lexicon: _kSettingsPreviewLexicon,
          )
        : const <WordGloss>[];

    return Container(
      key: const Key('settings_font_size_preview'),
      padding: const EdgeInsets.all(LingferTokens.space16),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(LingferTokens.cardRadius),
        border: Border.all(color: palette.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          GlossedParagraphText(
            paragraphId: 'settings-font-preview',
            text: LingferStrings.settingsFontPreviewBody,
            glosses: glosses,
            fontSize: scale.bodyFontSize,
            glossEnabled: isEnglish && prefs.glossEnabled,
            showWordMarks: isEnglish,
            lexicon: _kSettingsPreviewLexicon,
          ),
          const SizedBox(height: LingferTokens.space12),
          Container(height: 1, color: palette.divider),
          const SizedBox(height: LingferTokens.space12),
          Text(
            LingferStrings.settingsFontPreviewSense,
            key: const Key('settings_preview_sense'),
            style: TextStyle(
              color: palette.ink,
              fontSize: scale.primarySenseFontSize,
              fontWeight: FontWeight.w600,
              height: 1.4,
            ),
          ),
          const SizedBox(height: LingferTokens.space4),
          Text(
            LingferStrings.settingsFontPreviewExample,
            key: const Key('settings_preview_example'),
            style: TextStyle(
              fontFamily: LingferTokens.bodySerifFamily,
              color: palette.inkSecondary,
              fontSize: scale.secondarySenseFontSize,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}
