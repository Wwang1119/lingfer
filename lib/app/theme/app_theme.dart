import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'tokens.dart';

const String _kThemePrefKey = 'lingfer.v2.theme_kind';

/// SharedPreferences provider overridden at app bootstrap or in tests.
final sharedPreferencesProvider = Provider<SharedPreferences?>((ref) => null);

/// Controller managing the active [LingferThemeKind].
class ThemeKindNotifier extends Notifier<LingferThemeKind> {
  @override
  LingferThemeKind build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final raw = prefs?.getString(_kThemePrefKey);
    for (final kind in LingferThemeKind.values) {
      if (kind.name == raw) {
        return kind;
      }
    }
    return LingferThemeKind.light;
  }

  Future<void> setTheme(LingferThemeKind kind) async {
    state = kind;
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs?.setString(_kThemePrefKey, kind.name);
  }
}

final themeKindProvider =
    NotifierProvider<ThemeKindNotifier, LingferThemeKind>(
  ThemeKindNotifier.new,
);

final paletteProvider = Provider<LingferPalette>(
  (ref) => LingferPalette.of(ref.watch(themeKindProvider)),
);

/// Theme extension carrying [LingferPalette] through Material/Cupertino trees.
@immutable
class LingferThemeExtension extends ThemeExtension<LingferThemeExtension> {
  const LingferThemeExtension({required this.palette});

  final LingferPalette palette;

  @override
  LingferThemeExtension copyWith({LingferPalette? palette}) {
    return LingferThemeExtension(palette: palette ?? this.palette);
  }

  @override
  LingferThemeExtension lerp(
    covariant ThemeExtension<LingferThemeExtension>? other,
    double t,
  ) {
    if (other is! LingferThemeExtension) {
      return this;
    }
    return t < 0.5 ? this : other;
  }
}

/// Builds cohesive Material + Cupertino theme data from [LingferPalette].
abstract final class LingferAppTheme {
  /// Returns a [SystemUiOverlayStyle] whose status-bar text/icons contrast
  /// cleanly against [kind] on both iOS (Dynamic Island / notch) and Android.
  static SystemUiOverlayStyle systemOverlayStyleFor(LingferThemeKind kind) {
    final p = LingferPalette.of(kind);
    final isDark = p.brightness == Brightness.dark;
    final base = isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark;
    return base.copyWith(
      statusBarColor: Colors.transparent,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      systemNavigationBarColor: p.background,
      systemNavigationBarIconBrightness:
          isDark ? Brightness.light : Brightness.dark,
    );
  }

  static ThemeData buildMaterialTheme(LingferThemeKind kind) {
    final p = LingferPalette.of(kind);
    final isDark = p.brightness == Brightness.dark;
    final baseScheme =
        isDark ? const ColorScheme.dark() : const ColorScheme.light();
    final overlayStyle = systemOverlayStyleFor(kind);

    return ThemeData(
      useMaterial3: true,
      brightness: p.brightness,
      scaffoldBackgroundColor: p.background,
      canvasColor: p.surface,
      dividerColor: p.divider,
      appBarTheme: AppBarTheme(
        backgroundColor: p.background,
        foregroundColor: p.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: overlayStyle,
      ),
      colorScheme: baseScheme.copyWith(
        primary: p.brand,
        onPrimary: p.onBrand,
        surface: p.surface,
        onSurface: p.ink,
        error: p.danger,
      ),
      cupertinoOverrideTheme: CupertinoThemeData(
        brightness: p.brightness,
        primaryColor: p.brand,
        scaffoldBackgroundColor: p.background,
        barBackgroundColor: p.surface,
        textTheme: CupertinoTextThemeData(
          primaryColor: p.brand,
          textStyle: TextStyle(
            color: p.ink,
            fontSize: LingferTokens.fontSizeBody,
          ),
        ),
      ),
      textTheme: TextTheme(
        displaySmall: TextStyle(
          color: p.ink,
          fontSize: LingferTokens.fontSizeLargeTitle,
          fontWeight: FontWeight.w600,
        ),
        titleLarge: TextStyle(
          color: p.ink,
          fontSize: LingferTokens.fontSizePageTitle,
          fontWeight: FontWeight.w600,
        ),
        titleMedium: TextStyle(
          color: p.ink,
          fontSize: LingferTokens.fontSizeCardTitle,
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: TextStyle(
          color: p.ink,
          fontSize: LingferTokens.fontSizeBody,
        ),
        bodySmall: TextStyle(
          color: p.inkSecondary,
          fontSize: LingferTokens.fontSizeCaption,
        ),
      ),
      extensions: <ThemeExtension<dynamic>>[
        LingferThemeExtension(palette: p),
      ],
    );
  }

  static LingferPalette paletteOf(BuildContext context) {
    final ext = Theme.of(context).extension<LingferThemeExtension>();
    return ext?.palette ?? LingferPalette.light;
  }
}
