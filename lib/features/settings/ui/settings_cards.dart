import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/reading_prefs.dart';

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
        ],
      ),
    );
  }
}
