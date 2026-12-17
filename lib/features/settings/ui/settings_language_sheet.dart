import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/reading_prefs.dart';

const List<(ReadingLanguage, String, String, String)>
    kSettingsLanguageDescriptors =
    <(ReadingLanguage, String, String, String)>[
  (
    ReadingLanguage.english,
    LingferStrings.langEnglish,
    'Aa',
    '分级词注 · 句中释义',
  ),
  (
    ReadingLanguage.japanese,
    LingferStrings.langJapanese,
    'あ',
    '纯净阅读 · 选段译导',
  ),
  (
    ReadingLanguage.european,
    LingferStrings.langEuropean,
    'Ä',
    '纯净阅读 · 选段译导',
  ),
  (
    ReadingLanguage.chinese,
    LingferStrings.langChinese,
    '文',
    '纯净阅读 · 白话释导',
  ),
  (
    ReadingLanguage.other,
    LingferStrings.langOther,
    '···',
    '纯净阅读 · 选段译导',
  ),
];

String settingsLanguageDisplayLabel(ReadingLanguage lang) {
  for (final (candidate, label, _, _) in kSettingsLanguageDescriptors) {
    if (candidate == lang) return label;
  }
  return LingferStrings.langEnglish;
}

/// Builds the single-section native iOS `UIMenu` items for `原文语言` (`Scheme A`),
/// displaying native checkmarks (`.on`) and reading-consequence subtitles.
List<List<IosPullDownMenuItem>> buildSettingsLanguageNativeMenuSections(
  ReadingLanguage current,
) {
  return <List<IosPullDownMenuItem>>[
    <IosPullDownMenuItem>[
      for (final (lang, label, _, subtitle) in kSettingsLanguageDescriptors)
        IosPullDownMenuItem(
          id: lang.code,
          title: label,
          subtitle: subtitle,
          selected: lang == current,
        ),
    ],
  ];
}

/// Platform-adaptive source language picker sheet used on Android (Material
/// single-choice radio list) and headless non-UIKit widget tests (`R3`).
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
      maxHeightFactor: 0.76,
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
              for (var i = 0;
                  i < kSettingsLanguageDescriptors.length;
                  i++) ...<Widget>[
                if (i > 0) Container(height: 1, color: palette.divider),
                _LanguagePickerRow(
                  language: kSettingsLanguageDescriptors[i].$1,
                  label: kSettingsLanguageDescriptors[i].$2,
                  emblem: kSettingsLanguageDescriptors[i].$3,
                  subtitle: kSettingsLanguageDescriptors[i].$4,
                  isSelected: selected == kSettingsLanguageDescriptors[i].$1,
                  isAppleChecklist: isApple,
                  palette: palette,
                  onSelect: () {
                    HapticFeedback.selectionClick();
                    ref
                        .read(readingPrefsProvider.notifier)
                        .setReadingLanguage(kSettingsLanguageDescriptors[i].$1);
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
    required this.emblem,
    required this.subtitle,
    required this.isSelected,
    required this.isAppleChecklist,
    required this.palette,
    required this.onSelect,
  });

  final ReadingLanguage language;
  final String label;
  final String emblem;
  final String subtitle;
  final bool isSelected;
  final bool isAppleChecklist;
  final LingferPalette palette;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final isDark = palette.brightness == Brightness.dark;
    final badgeTint = isSelected
        ? (isDark ? LingferTokens.brandPillDark : LingferTokens.brandPillLight)
        : palette.background;

    return GestureDetector(
      key: ValueKey<String>('settings_lang_option_${language.code}'),
      behavior: HitTestBehavior.opaque,
      onTap: onSelect,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: LingferTokens.minTouchTarget + 8,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: LingferTokens.space16,
            vertical: 11,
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
              ] else ...<Widget>[
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: badgeTint,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: isSelected
                          ? palette.brand.withValues(alpha: 0.35)
                          : palette.divider,
                    ),
                  ),
                  child: Text(
                    emblem,
                    style: TextStyle(
                      fontFamily: LingferTokens.bodySerifFamily,
                      color: isSelected ? palette.brand : palette.inkSecondary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: LingferTokens.space12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      label,
                      style: TextStyle(
                        color: palette.ink,
                        fontSize: LingferTokens.fontSizeBody - 1,
                        fontWeight:
                            isSelected ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: palette.inkSecondary,
                        fontSize: LingferTokens.fontSizeCaption - 1,
                      ),
                    ),
                  ],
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

/// Source-language setting row hosting native iOS `UIMenu` (`Scheme A`) over an
/// Apple HIG pull-down capsule (`英语 ⌄`), with sheet fallback on Android/tests.
class SettingsSourceLanguageRow extends StatefulWidget {
  const SettingsSourceLanguageRow({
    required this.currentLanguage,
    required this.palette,
    required this.onSelectLanguage,
    required this.onOpenFallbackPicker,
    super.key,
  });

  final ReadingLanguage currentLanguage;
  final LingferPalette palette;
  final ValueChanged<ReadingLanguage> onSelectLanguage;
  final VoidCallback onOpenFallbackPicker;

  @override
  State<SettingsSourceLanguageRow> createState() =>
      _SettingsSourceLanguageRowState();
}

class _SettingsSourceLanguageRowState extends State<SettingsSourceLanguageRow> {
  bool _menuOpen = false;

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    final isDark = palette.brightness == Brightness.dark;
    final currentLabel = settingsLanguageDisplayLabel(widget.currentLanguage);
    final pillBg = _menuOpen
        ? (isDark ? LingferTokens.brandPillDark : LingferTokens.brandPillLight)
        : palette.background;

    final rowContent = ConstrainedBox(
      constraints: const BoxConstraints(
        minWidth: double.infinity,
        minHeight: 40,
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: LingferTokens.space12,
        runSpacing: LingferTokens.space8,
        children: <Widget>[
          Text(
            LingferStrings.readingLanguageSetting,
            style: TextStyle(
              color: palette.ink,
              fontSize: LingferTokens.fontSizeCardTitle,
              fontWeight: FontWeight.w600,
            ),
          ),
          AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: pillBg,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: _menuOpen
                    ? palette.brand.withValues(alpha: 0.45)
                    : palette.divider,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  currentLabel,
                  key: const Key('settings_source_language_value'),
                  style: TextStyle(
                    color: _menuOpen ? palette.brand : palette.ink,
                    fontSize: LingferTokens.fontSizeCaption + 2,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(width: 5),
                Icon(
                  CupertinoIcons.chevron_up_chevron_down,
                  size: 13.5,
                  color: _menuOpen ? palette.brand : palette.inkSecondary,
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return IosPullDownMenuAnchor(
      key: const Key('settings_source_language_row'),
      accessibilityLabel:
          '${LingferStrings.readingLanguageSetting}，$currentLabel',
      sections:
          buildSettingsLanguageNativeMenuSections(widget.currentLanguage),
      onMenuVisibilityChanged: (open) {
        if (mounted && _menuOpen != open) {
          setState(() => _menuOpen = open);
        }
      },
      onSelected: (code) =>
          widget.onSelectLanguage(ReadingLanguage.fromCode(code)),
      onFallbackTap: widget.onOpenFallbackPicker,
      child: rowContent,
    );
  }
}
