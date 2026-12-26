import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/storage/app_preferences.dart';
import '../../../core/storage/preference_write.dart';
import '../../importer/data/v1_vocab_migrator.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../../reader/domain/reading_mode.dart';

const String _kUserLevelKey = 'lingfer.v2.user_level';
const String _kGlossDensityKey = 'lingfer.v2.gloss_density';
const String _kGlossEnabledKey = 'lingfer.v2.gloss_enabled';
const _lineSpacingKey = 'lingfer.v2.reader_line_spacing';
const _readingMarginKey = 'lingfer.v2.reader_margin';
const String _kReaderFontSizeKey = 'lingfer.v2.reader_font_size';
const String _kOnboardingDoneKey = 'lingfer.v2.onboarding_done';
const String _kMigrationDoneKey = 'lingfer.v2.v1_migrated';
const String _kNewBookModeKey = 'lingfer.v2.new_book_mode';
const String _kReadingLanguageKey = 'lingfer.v2.reading_language';
const String _kTypographyHintShownKey = 'lingfer.v2.typography_hint_shown';
const String _kIosBottomBarModeKey = 'lingfer.v2.ios_bottom_bar_mode';
const String _kAdaptiveGlossKey = 'lingfer.v2.adaptive_gloss_enabled';

/// Switchable iOS bottom navigation bar modes (`P2 · 让底栏有连续感`):
/// - [flutterCapsule]: baseline Flutter continuous & interruptible capsule;
/// - [nativeGlass]: iOS 26+ `UIGlassContainerEffect` + `UIGlassEffect` capsule;
/// - [systemTabBar]: iOS 26+ native `UITabBar` Liquid Glass tab bar.
enum IosBottomBarMode {
  flutterCapsule('flutter'),
  nativeGlass('glass'),
  systemTabBar('uitabbar');

  const IosBottomBarMode(this.code);
  final String code;

  static IosBottomBarMode fromCode(String? raw) {
    if (raw == null || raw.isEmpty) return IosBottomBarMode.nativeGlass;
    for (final mode in IosBottomBarMode.values) {
      if (mode.code == raw || mode.name == raw) return mode;
    }
    return IosBottomBarMode.nativeGlass;
  }
}

/// Derived typography scale rooted solely in [ReadingPrefs.readerFontSize] (`R1`).
/// - Body text & primary word-card sense use `s` (`16 / 18 / 20 / 22`).
/// - Paragraph translation uses `s - 1` (`15 / 17 / 19 / 21`).
/// - Contextual explanation notes & example sentences use `s - 2` (`14 / 16 / 18 / 20`).
/// - Inline ruby glosses stay separately measured at [LingferTokens.fontSizeGloss].
@immutable
class ReaderTypographyScale {
  const ReaderTypographyScale._({
    required this.stepIndex,
    required this.bodyFontSize,
  });

  factory ReaderTypographyScale.fromFontSize(double rawSize) {
    final idx = LingferTokens.readerFontSizes.indexOf(rawSize);
    if (idx >= 0) {
      return ReaderTypographyScale._(
        stepIndex: idx,
        bodyFontSize: LingferTokens.readerFontSizes[idx],
      );
    }
    final defaultIdx = LingferTokens.readerFontSizes.indexOf(
      LingferTokens.defaultReaderFontSize,
    );
    return ReaderTypographyScale._(
      stepIndex: defaultIdx >= 0 ? defaultIdx : 1,
      bodyFontSize: LingferTokens.defaultReaderFontSize,
    );
  }

  final int stepIndex;
  final double bodyFontSize;

  double get primarySenseFontSize => bodyFontSize;
  double get translationFontSize => bodyFontSize - 1;
  double get secondarySenseFontSize => bodyFontSize - 2;
  double get phoneticFontSize => bodyFontSize - 2;
  double get lemmaTitleFontSize =>
      (bodyFontSize + 4).clamp(LingferTokens.fontSizePageTitle, 26.0);
  double get inlineGlossFontSize => LingferTokens.fontSizeGloss;

  bool get canDecrease => stepIndex > 0;
  bool get canIncrease => stepIndex < LingferTokens.readerFontSizes.length - 1;

  double? get previousSize =>
      canDecrease ? LingferTokens.readerFontSizes[stepIndex - 1] : null;
  double? get nextSize =>
      canIncrease ? LingferTokens.readerFontSizes[stepIndex + 1] : null;
}

enum ReadingLanguage {
  english('en'),
  japanese('ja'),
  european('eu'),
  chinese('zh'),
  other('other');

  const ReadingLanguage(this.code);
  final String code;

  bool get isEnglish => this == ReadingLanguage.english;
  bool get isChinese => this == ReadingLanguage.chinese;
  bool get isCjkScript =>
      this == ReadingLanguage.japanese || this == ReadingLanguage.chinese;

  static ReadingLanguage fromCode(String? raw) {
    if (raw == null || raw.isEmpty) return ReadingLanguage.english;
    for (final lang in ReadingLanguage.values) {
      if (lang.code == raw || lang.name == raw) return lang;
    }
    return ReadingLanguage.english;
  }
}

@immutable
class ReadingPrefs {
  const ReadingPrefs({
    this.readingLanguage = ReadingLanguage.english,
    this.userLevel = 3, // CET-4 default
    this.glossDensity = GlossDensity.medium,
    this.glossEnabled = true,
    this.readerFontSize = LingferTokens.defaultReaderFontSize,
    this.spacingStep = 0,
    this.marginStep = 0,
    this.onboardingCompleted = false,
    this.newBookDefaultMode,
    this.typographyHintShown = false,
    this.iosBottomBarMode = IosBottomBarMode.nativeGlass,
    this.adaptiveGlossEnabled = false,
  });

  final ReadingLanguage readingLanguage;
  final int userLevel;
  final GlossDensity glossDensity;
  final bool glossEnabled;
  final double readerFontSize;
  final int spacingStep, marginStep;

  double get readerMargin =>
      LingferTokens.readerHorizontalPadding + marginStep * 8;
  double get lineSpacingDelta => spacingStep * 0.18;
  final bool onboardingCompleted;

  /// `null` = auto-derive by `sourceType` (`catalog` -> `study`, else `reading`).
  final String? newBookDefaultMode;
  ReadingMode? get defaultReadingMode =>
      ReadingMode.tryParse(newBookDefaultMode);
  final bool typographyHintShown;
  final IosBottomBarMode iosBottomBarMode;

  /// Preserves original level-based grading by default (`false`) for existing
  /// users; opt-in toggle in Settings enables personal profile promotion (`L2`).
  final bool adaptiveGlossEnabled;

  ReaderTypographyScale get typographyScale =>
      ReaderTypographyScale.fromFontSize(readerFontSize);

  ReadingPrefs copyWith({
    ReadingLanguage? readingLanguage,
    int? userLevel,
    GlossDensity? glossDensity,
    bool? glossEnabled,
    double? readerFontSize,
    int? spacingStep,
    int? marginStep,
    bool? onboardingCompleted,
    String? Function()? newBookDefaultMode,
    bool? typographyHintShown,
    IosBottomBarMode? iosBottomBarMode,
    bool? adaptiveGlossEnabled,
  }) {
    return ReadingPrefs(
      readingLanguage: readingLanguage ?? this.readingLanguage,
      userLevel: userLevel ?? this.userLevel,
      glossDensity: glossDensity ?? this.glossDensity,
      glossEnabled: glossEnabled ?? this.glossEnabled,
      readerFontSize: readerFontSize ?? this.readerFontSize,
      spacingStep: spacingStep ?? this.spacingStep,
      marginStep: marginStep ?? this.marginStep,
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
      newBookDefaultMode: newBookDefaultMode != null
          ? newBookDefaultMode()
          : this.newBookDefaultMode,
      typographyHintShown: typographyHintShown ?? this.typographyHintShown,
      iosBottomBarMode: iosBottomBarMode ?? this.iosBottomBarMode,
      adaptiveGlossEnabled: adaptiveGlossEnabled ?? this.adaptiveGlossEnabled,
    );
  }
}

class ReadingPrefsNotifier extends Notifier<ReadingPrefs> {
  @override
  ReadingPrefs build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    if (prefs == null) {
      return const ReadingPrefs();
    }
    final storedLevel = prefs.stored<int>(_kUserLevelKey);
    final level =
        (storedLevel ??
                V1LegacyStateMigrator.mapV1VocabularyLevel(
                  prefs.stored<String>('companion_level_v1'),
                ) ??
                3)
            .clamp(1, 7);
    final rawDensity = prefs.stored<String>(_kGlossDensityKey);
    final density = GlossDensity.values.firstWhere(
      (d) => d.name == rawDensity,
      orElse: () => GlossDensity.medium,
    );
    final enabled = prefs.stored<bool>(_kGlossEnabledKey) ?? true;
    final rawSize =
        prefs.stored<num>(_kReaderFontSizeKey)?.toDouble() ??
        LingferTokens.defaultReaderFontSize;
    final size = LingferTokens.readerFontSizes.contains(rawSize)
        ? rawSize
        : LingferTokens.defaultReaderFontSize;
    final hasLegacyV1UserData =
        prefs.containsKey('lens_shelf_v2') ||
        prefs.containsKey('companion_level_v1') ||
        prefs.containsKey('companion_saved_v1');
    final onboardingDone =
        prefs.stored<bool>(_kOnboardingDoneKey) ?? hasLegacyV1UserData;
    final rawNewMode = prefs.stored<String>(_kNewBookModeKey);
    final lang = ReadingLanguage.fromCode(
      prefs.stored<String>(_kReadingLanguageKey),
    );
    final hintShown = prefs.stored<bool>(_kTypographyHintShownKey) ?? false;
    final barMode = IosBottomBarMode.fromCode(
      prefs.stored<String>(_kIosBottomBarModeKey),
    );
    final adaptiveEnabled = prefs.stored<bool>(_kAdaptiveGlossKey) ?? false;

    return ReadingPrefs(
      readingLanguage: lang,
      userLevel: level,
      glossDensity: density,
      glossEnabled: enabled,
      readerFontSize: size,
      spacingStep: (prefs.stored<int>(_lineSpacingKey) ?? 0).clamp(-1, 1),
      marginStep: (prefs.stored<int>(_readingMarginKey) ?? 0).clamp(-1, 1),
      onboardingCompleted: onboardingDone,
      newBookDefaultMode: ReadingMode.tryParse(rawNewMode)?.storageKey,
      typographyHintShown: hintShown,
      iosBottomBarMode: barMode,
      adaptiveGlossEnabled: adaptiveEnabled,
    );
  }

  Future<void> _save(String key, Object? value) =>
      ref.read(settingWritesProvider.notifier).put(key, value);

  Future<void> setAdaptiveGlossEnabled(bool enabled) async {
    state = state.copyWith(adaptiveGlossEnabled: enabled);
    await _save(_kAdaptiveGlossKey, enabled);
  }

  Future<void> setIosBottomBarMode(IosBottomBarMode mode) async {
    state = state.copyWith(iosBottomBarMode: mode);
    await _save(_kIosBottomBarModeKey, mode.code);
  }

  Future<void> setReadingLanguage(ReadingLanguage language) async {
    state = state.copyWith(readingLanguage: language);
    await _save(_kReadingLanguageKey, language.code);
  }

  Future<void> setNewBookDefaultMode(String? mode) async {
    final valid = ReadingMode.tryParse(mode)?.storageKey;
    state = state.copyWith(newBookDefaultMode: () => valid);
    await _save(_kNewBookModeKey, valid);
  }

  Future<void> setUserLevel(int level) async {
    final clamped = level.clamp(1, 7);
    state = state.copyWith(userLevel: clamped);
    await _save(_kUserLevelKey, clamped);
  }

  Future<void> setGlossDensity(GlossDensity density) async {
    state = state.copyWith(glossDensity: density);
    await _save(_kGlossDensityKey, density.name);
  }

  Future<void> setGlossEnabled(bool enabled) async {
    state = state.copyWith(glossEnabled: enabled);
    await _save(_kGlossEnabledKey, enabled);
  }

  Future<void> setPageLayout({
    int? spacing,
    int? margin,
    bool reset = false,
  }) async {
    state = state.copyWith(
      spacingStep: reset ? 0 : spacing?.clamp(-1, 1),
      marginStep: reset ? 0 : margin?.clamp(-1, 1),
      readerFontSize: reset ? LingferTokens.defaultReaderFontSize : null,
    );
    await Future.wait([
      if (spacing != null || reset) _save(_lineSpacingKey, state.spacingStep),
      if (margin != null || reset) _save(_readingMarginKey, state.marginStep),
      if (reset) _save(_kReaderFontSizeKey, state.readerFontSize),
    ]);
  }

  Future<void> setReaderFontSize(double fontSize) async {
    if (!LingferTokens.readerFontSizes.contains(fontSize)) {
      return;
    }
    state = state.copyWith(readerFontSize: fontSize);
    await _save(_kReaderFontSizeKey, fontSize);
  }

  Future<void> stepReaderFontSize(int delta) async {
    if (delta == 0) return;
    final scale = state.typographyScale;
    final target = delta < 0 ? scale.previousSize : scale.nextSize;
    if (target != null) {
      await setReaderFontSize(target);
    }
  }

  Future<void> markTypographyHintShown() async {
    if (state.typographyHintShown) return;
    state = state.copyWith(typographyHintShown: true);
    await _save(_kTypographyHintShownKey, true);
  }

  /// Reading and opening incoming files must work even if preferences fail.
  /// The current session can continue, but the next launch may show onboarding.
  Future<bool> setOnboardingCompleted(bool completed) async {
    state = state.copyWith(onboardingCompleted: completed);
    try {
      final prefs = ref.read(sharedPreferencesProvider);
      return prefs != null &&
          await prefs.setBool(_kOnboardingDoneKey, completed);
    } catch (_) {
      return false;
    }
  }

  bool get isV1MigrationDone =>
      ref.read(sharedPreferencesProvider)?.stored<bool>(_kMigrationDoneKey) ==
      true;

  Future<void> markV1MigrationDone() async {
    final prefs = ref.read(sharedPreferencesProvider);
    if (prefs != null) {
      await writePreferenceChecked(
        prefs,
        () => prefs.setBool(_kMigrationDoneKey, true),
      );
    }
  }
}

final readingPrefsProvider =
    NotifierProvider<ReadingPrefsNotifier, ReadingPrefs>(
      ReadingPrefsNotifier.new,
    );
