import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/reading_prefs.dart';

const List<(ReadingLanguage, String)> kSettingsLanguageOptions =
    <(ReadingLanguage, String)>[
  (ReadingLanguage.english, LingferStrings.langEnglish),
  (ReadingLanguage.japanese, LingferStrings.langJapanese),
  (ReadingLanguage.european, LingferStrings.langEuropean),
  (ReadingLanguage.chinese, LingferStrings.langChinese),
  (ReadingLanguage.other, LingferStrings.langOther),
];

String settingsLanguageDisplayLabel(ReadingLanguage lang) {
  for (final (candidate, label) in kSettingsLanguageOptions) {
    if (candidate == lang) return label;
  }
  return LingferStrings.langEnglish;
}

/// Platform-adaptive source language picker (`R3`):
/// - iOS / macOS: grouped checkmark list (`✓` on selected row)
/// - Android: single-choice radio list
/// Selecting non-English collapses English-only preferences without clearing
/// previously saved `userLevel`, `glossDensity`, or `newBookDefaultMode`.
class SettingsLanguagePickerSheet extends ConsumerWidget {
  const SettingsLanguagePickerSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = LingferAppTheme.paletteOf(context);
    final selected = ref.watch(
      readingPrefsProvider.select((p) => p.readingLanguage),
    );
    final platform = Theme.of(context).platform;
    final isApple =
        platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;

    return LingferBottomSheetShell(
      title: LingferStrings.readingLanguageSetting,
      maxHeightFactor: 0.72,
      child: SingleChildScrollView(
        child: Container(
          key: Key(
            isApple
                ? 'settings_language_ios_checklist'
                : 'settings_language_android_radiolist',
          ),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(LingferTokens.cardRadius),
            border: Border.all(color: palette.divider),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (var i = 0; i < kSettingsLanguageOptions.length; i++) ...<Widget>[
                if (i > 0) Container(height: 1, color: palette.divider),
                _LanguagePickerRow(
                  language: kSettingsLanguageOptions[i].$1,
                  label: kSettingsLanguageOptions[i].$2,
                  isSelected: selected == kSettingsLanguageOptions[i].$1,
                  isAppleChecklist: isApple,
                  palette: palette,
                  onSelect: () {
                    ref
                        .read(readingPrefsProvider.notifier)
                        .setReadingLanguage(kSettingsLanguageOptions[i].$1);
                    Navigator.of(context).maybePop();
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _LanguagePickerRow extends StatelessWidget {
  const _LanguagePickerRow({
    required this.language,
    required this.label,
    required this.isSelected,
    required this.isAppleChecklist,
    required this.palette,
    required this.onSelect,
  });

  final ReadingLanguage language;
  final String label;
  final bool isSelected;
  final bool isAppleChecklist;
  final LingferPalette palette;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: ValueKey<String>('settings_lang_option_${language.code}'),
      behavior: HitTestBehavior.opaque,
      onTap: onSelect,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: LingferTokens.minTouchTarget,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: LingferTokens.space16,
            vertical: LingferTokens.space12,
          ),
          child: Row(
            children: <Widget>[
              if (!isAppleChecklist) ...<Widget>[
                Icon(
                  isSelected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  key: ValueKey<String>(
                    'settings_lang_radio_${language.code}_${isSelected ? "on" : "off"}',
                  ),
                  size: 20,
                  color: isSelected ? palette.brand : palette.inkSecondary,
                ),
                const SizedBox(width: LingferTokens.space12),
              ],
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: palette.ink,
                    fontSize: LingferTokens.fontSizeBody - 1,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
              if (isAppleChecklist && isSelected) ...<Widget>[
                const SizedBox(width: LingferTokens.space8),
                Icon(
                  CupertinoIcons.checkmark_alt,
                  key: ValueKey<String>(
                    'settings_lang_check_${language.code}',
                  ),
                  size: 19,
                  color: palette.brand,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
