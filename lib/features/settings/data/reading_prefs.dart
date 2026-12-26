import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/storage/preference_write.dart';
import '../../importer/data/v1_vocab_migrator.dart';
import '../../lexicon/domain/lexicon_models.dart';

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
    final inheritedV1Level = !prefs.containsKey(_kUserLevelKey)
        ? V1LegacyStateMigrator.mapV1VocabularyLevel(
            prefs.getString('companion_level_v1'),
          )
        : null;
    final level = (prefs.getInt(_kUserLevelKey) ?? inheritedV1Level ?? 3).clamp(
      1,
      7,
    );
    final rawDensity = prefs.getString(_kGlossDensityKey);
    final density = GlossDensity.values.firstWhere(
      (d) => d.name == rawDensity,
      orElse: () => GlossDensity.medium,
    );
    final enabled = prefs.getBool(_kGlossEnabledKey) ?? true;
    final rawSize =
        prefs.getDouble(_kReaderFontSizeKey) ??
        LingferTokens.defaultReaderFontSize;
    final size = LingferTokens.readerFontSizes.contains(rawSize)
        ? rawSize
        : LingferTokens.defaultReaderFontSize;
    final hasLegacyV1UserData =
        prefs.containsKey('lens_shelf_v2') ||
        prefs.containsKey('companion_level_v1') ||
        prefs.containsKey('companion_saved_v1');
    final onboardingDone =
        prefs.getBool(_kOnboardingDoneKey) ?? hasLegacyV1UserData;
    final rawNewMode = prefs.getString(_kNewBookModeKey);
    final lang = ReadingLanguage.fromCode(
      prefs.getString(_kReadingLanguageKey),
    );
    final hintShown = prefs.getBool(_kTypographyHintShownKey) ?? false;
    final barMode = IosBottomBarMode.fromCode(
      prefs.getString(_kIosBottomBarModeKey),
    );
    final adaptiveEnabled = prefs.getBool(_kAdaptiveGlossKey) ?? false;

    return ReadingPrefs(
      readingLanguage: lang,
      userLevel: level,
      glossDensity: density,
      glossEnabled: enabled,
      readerFontSize: size,
      spacingStep: (prefs.getInt(_lineSpacingKey) ?? 0).clamp(-1, 1),
      marginStep: (prefs.getInt(_readingMarginKey) ?? 0).clamp(-1, 1),
      onboardingCompleted: onboardingDone,
      newBookDefaultMode: (rawNewMode != null && rawNewMode.isNotEmpty)
          ? rawNewMode
          : null,
      typographyHintShown: hintShown,
      iosBottomBarMode: barMode,
      adaptiveGlossEnabled: adaptiveEnabled,
    );
  }

  Future<void> setAdaptiveGlossEnabled(bool enabled) async {
    state = state.copyWith(adaptiveGlossEnabled: enabled);
    await ref
        .read(sharedPreferencesProvider)
        ?.setBool(_kAdaptiveGlossKey, enabled);
  }

  Future<void> setIosBottomBarMode(IosBottomBarMode mode) async {
    state = state.copyWith(iosBottomBarMode: mode);
    await ref
        .read(sharedPreferencesProvider)
        ?.setString(_kIosBottomBarModeKey, mode.code);
  }

  Future<void> setReadingLanguage(ReadingLanguage language) async {
    state = state.copyWith(readingLanguage: language);
    await ref
        .read(sharedPreferencesProvider)
        ?.setString(_kReadingLanguageKey, language.code);
  }

  Future<void> setNewBookDefaultMode(String? mode) async {
    state = state.copyWith(newBookDefaultMode: () => mode);
    final prefs = ref.read(sharedPreferencesProvider);
    if (mode == null || mode.isEmpty) {
      await prefs?.remove(_kNewBookModeKey);
    } else {
      await prefs?.setString(_kNewBookModeKey, mode);
    }
  }

  Future<void> setUserLevel(int level) async {
    final clamped = level.clamp(1, 7);
    state = state.copyWith(userLevel: clamped);
    await ref.read(sharedPreferencesProvider)?.setInt(_kUserLevelKey, clamped);
  }

  Future<void> setGlossDensity(GlossDensity density) async {
    state = state.copyWith(glossDensity: density);
    await ref
        .read(sharedPreferencesProvider)
        ?.setString(_kGlossDensityKey, density.name);
  }

  Future<void> setGlossEnabled(bool enabled) async {
    state = state.copyWith(glossEnabled: enabled);
    await ref
        .read(sharedPreferencesProvider)
        ?.setBool(_kGlossEnabledKey, enabled);
  }

  Future<void> setPageLayout({
    int? spacing,
    int? margin,
    bool reset = false,
  }) async {
    final prefs = ref.read(sharedPreferencesProvider);
    state = state.copyWith(
      spacingStep: reset ? 0 : spacing?.clamp(-1, 1),
      marginStep: reset ? 0 : margin?.clamp(-1, 1),
      readerFontSize: reset ? LingferTokens.defaultReaderFontSize : null,
    );
    await Future.wait([
      if (prefs != null && (spacing != null || reset))
        prefs.setInt(_lineSpacingKey, state.spacingStep),
      if (prefs != null && (margin != null || reset))
        prefs.setInt(_readingMarginKey, state.marginStep),
      if (prefs != null && reset)
        prefs.setDouble(_kReaderFontSizeKey, state.readerFontSize),
    ]);
  }

  Future<void> setReaderFontSize(double fontSize) async {
    if (!LingferTokens.readerFontSizes.contains(fontSize)) {
      return;
    }
    state = state.copyWith(readerFontSize: fontSize);
    await ref
        .read(sharedPreferencesProvider)
        ?.setDouble(_kReaderFontSizeKey, fontSize);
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
    await ref
        .read(sharedPreferencesProvider)
        ?.setBool(_kTypographyHintShownKey, true);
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
      ref.read(sharedPreferencesProvider)?.get(_kMigrationDoneKey) == true;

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
