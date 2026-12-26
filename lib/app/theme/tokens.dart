import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';

/// Reading theme mode supported by Lingfer v2.
enum LingferThemeKind { light, sepia, dark }

/// Color palette for a specific [LingferThemeKind].
@immutable
class LingferPalette {
  const LingferPalette({
    required this.kind,
    required this.brightness,
    required this.background,
    required this.surface,
    required this.ink,
    required this.inkSecondary,
    required this.divider,
    required this.brand,
    required this.onBrand,
    required this.gloss,
    required this.revisit,
    required this.highlight,
    required this.success,
    required this.danger,
  });

  final LingferThemeKind kind;
  final Brightness brightness;
  final Color background;
  final Color surface;
  final Color ink;
  final Color inkSecondary;
  final Color divider;
  final Color brand;
  final Color onBrand;
  final Color gloss;
  final Color revisit;
  final Color highlight;
  final Color success;
  final Color danger;

  static const LingferPalette light = LingferPalette(
    kind: LingferThemeKind.light,
    brightness: Brightness.light,
    background: Color(0xFFFBFAF7),
    surface: Color(0xFFFFFFFF),
    ink: Color(0xFF1C1C1E),
    inkSecondary: Color(0xFF6E6E73),
    divider: Color(0xFFE5E2DC),
    brand: Color(0xFF162841),
    onBrand: Color(0xFFFFFFFF),
    gloss: Color(0xFF3F6E9E),
    revisit: Color(0xFFC98A1B),
    highlight: Color(0x73FFE58A),
    success: Color(0xFF2E7D4F),
    danger: Color(0xFFC53929),
  );

  static const LingferPalette sepia = LingferPalette(
    kind: LingferThemeKind.sepia,
    brightness: Brightness.light,
    background: Color(0xFFF5EEDC),
    surface: Color(0xFFFBF5E6),
    ink: Color(0xFF3B3024),
    inkSecondary: Color(0xFF7A6A55),
    divider: Color(0xFFE4D9C0),
    brand: Color(0xFF162841),
    onBrand: Color(0xFFFFFFFF),
    gloss: Color(0xFF7A5C3A),
    revisit: Color(0xFFB07A1A),
    highlight: Color(0x73F2D27A),
    success: Color(0xFF356E48),
    danger: Color(0xFFB83A28),
  );

  static const LingferPalette dark = LingferPalette(
    kind: LingferThemeKind.dark,
    brightness: Brightness.dark,
    background: Color(0xFF141518),
    surface: Color(0xFF1E2024),
    ink: Color(0xFFE8E6E1),
    inkSecondary: Color(0xFF9A9893),
    divider: Color(0xFF2C2E33),
    brand: Color(0xFF8FA8C8),
    onBrand: Color(0xFF141518),
    gloss: Color(0xFF8FB3D9),
    revisit: Color(0xFFE0A845),
    highlight: Color(0x996B5A1E),
    success: Color(0xFF66BB88),
    danger: Color(0xFFE57373),
  );

  static LingferPalette of(LingferThemeKind kind) {
    switch (kind) {
      case LingferThemeKind.light:
        return light;
      case LingferThemeKind.sepia:
        return sepia;
      case LingferThemeKind.dark:
        return dark;
    }
  }
}

/// Design tokens strictly following `docs/PLAN.md` Section 5.
abstract final class LingferTokens {
  // Spacing scale: strictly 4, 8, 12, 16, 24, 32
  static const double space4 = 4;
  static const double space8 = 8;
  static const double space12 = 12;
  static const double space16 = 16;
  static const double space24 = 24;
  static const double space32 = 32;

  // Reader & iPad editorial max-width tokens
  static const double readerPageTop = 22;
  static const double chapterTopLandscape = 54;
  static const double chapterTopPortrait = 64;
  static const double chapterBottom = 68;
  static const double readerHorizontalPadding = 24;
  static const double compactOuterWidthBreakpoint = 360;

  /// Responsive horizontal page/sheet padding: keeps `24dp` on standard phones
  /// (`>= 360dp`, e.g. iPhone & standard Android) and uses `16dp` on compact
  /// outer foldable screens (`< 360dp`, e.g. Galaxy Z Fold outer `344dp`).
  static double pageHorizontalPadding(BuildContext context) {
    return MediaQuery.sizeOf(context).width < compactOuterWidthBreakpoint
        ? space16
        : space24;
  }

  static const double readerMaxContentWidth = 640;
  static const double tabletPageMaxWidth = 720;
  static const double tabletShelfMaxWidth = 960;

  // Corner radii & touch targets (Phase E)
  static const double cardRadius = 16;
  static const double sheetRadius = 26;
  static const double minTouchTarget = 48;
  static const double primaryButtonHeight = 50;
  static const double sheetMaxWidth = 500;

  // Floating capsule navigation bar (Phase E)
  static const double floatingNavHeight = 62;
  static const double floatingNavRadius = 31;
  static const double floatingNavMaxWidthOuter = 312;
  static const double floatingNavMaxWidthInner = 340;
  static const double space48Clamp = 48;
  static const double androidM3BottomBarHeight = 72;
  static const double androidM3NavRailWidth = 84;
  static const double androidWideRailBreakpoint = 600;

  /// Bottom scroll padding so list tails stay completely clear of the active
  /// platform navigation chrome (`P2`: floating capsule on iOS, docked M3 bar
  /// on Android `< 600dp`, and compact margin when Android `>= 600dp` uses the
  /// left-docked M3 side navigation rail).
  static double floatingNavClearance(BuildContext context) {
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    if (defaultTargetPlatform == TargetPlatform.android) {
      final isWideRail =
          MediaQuery.sizeOf(context).width >= androidWideRailBreakpoint;
      if (isWideRail) {
        return space24 + safeBottom;
      }
      return androidM3BottomBarHeight + space24 + safeBottom;
    }
    return floatingNavHeight + space24 + space12 + safeBottom;
  }

  // Typography families
  static const String bodySerifFamily = 'Literata';
  static const mixedTextFallback = [
    'PingFang SC',
    'Noto Sans CJK SC',
    'Noto Sans CJK JP',
    'sans-serif',
  ];
  static const String displaySerifFamily = 'LingferDisplay';
  static const List<String> displaySerifFallback = <String>[
    'Songti SC',
    'STSongti-SC-Bold',
    'PingFang SC',
  ];
  static const String glossFontFamily = 'PingFang SC';

  static const Set<String> _bundledDisplaySerifHeadings = <String>{
    '书架',
    '生词',
    '设置',
    '语渡',
    '继续阅读',
    '精选原著',
    '预览已选图片',
    '原文语言',
    '数据与隐私',
    '阅读排版',
    '目录',
    '选择阅读模式',
    '查看原始 PDF',
    '输入验证码',
    '还没有收藏生词',
  };

  /// Selects the single uniform heading font family for [text]:
  /// - Bundled `Literata` for pure ASCII/Latin titles (headwords, English books);
  /// - Bundled `LingferDisplay` (`Noto Serif SC Semibold`) for headings with 100%
  ///   verified glyph coverage in `assets/fonts/lingfer-display-semibold.ttf`;
  /// - Uniform `PingFang SC` otherwise so mixed-font fallback never occurs.
  static String editorialHeadingFontFor(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return glossFontFamily;
    if (_bundledDisplaySerifHeadings.contains(trimmed)) {
      return displaySerifFamily;
    }
    final isPureAscii = trimmed.codeUnits.every((c) => c >= 0x20 && c <= 0x7E);
    return isPureAscii ? bodySerifFamily : glossFontFamily;
  }

  /// Editorial large page title (`书架 / 生词 / 设置`) pairing bundled Noto Serif SC
  /// (`LingferDisplay`) with tight optical tracking.
  static TextStyle largeDisplayTitleStyle(LingferPalette palette) => TextStyle(
    fontFamily: displaySerifFamily,
    fontFamilyFallback: displaySerifFallback,
    color: palette.ink,
    fontSize: 32,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.4,
    height: 1.18,
  );

  /// Editorial bottom-sheet title style adapting smoothly across Latin headwords,
  /// bundled Chinese display headings, and user-entered CJK titles.
  static TextStyle sheetTitleStyle(LingferPalette palette, String title) =>
      TextStyle(
        fontFamily: editorialHeadingFontFor(title),
        fontFamilyFallback: displaySerifFallback,
        color: palette.ink,
        fontSize: fontSizePageTitle - 2,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
      );

  /// Warm paper-matched recessed track fill for [LingferEditorialSegmentedBar].
  static Color segmentedTrackColor(LingferPalette palette) =>
      switch (palette.kind) {
        LingferThemeKind.light => const Color(0xFFF1EEE8),
        LingferThemeKind.sepia => const Color(0xFFEBE0C8),
        LingferThemeKind.dark => const Color(0xFF181A1F),
      };

  /// Elevated sliding thumb fill for [LingferEditorialSegmentedBar].
  static Color segmentedThumbColor(LingferPalette palette) =>
      switch (palette.kind) {
        LingferThemeKind.light => const Color(0xFFFFFFFF),
        LingferThemeKind.sepia => const Color(0xFFFCF7EB),
        LingferThemeKind.dark => const Color(0xFF282B33),
      };

  /// Restrained translucent/solid surface for [ReaderToolbarOverlay] (`P3`:
  /// theme-harmonized across Light, Sepia, and Dark, with crisp solid fallback).
  static Color readerToolbarSurface(
    LingferPalette palette, {
    required bool solidFallback,
  }) => switch (palette.kind) {
    LingferThemeKind.light =>
      solidFallback ? const Color(0xFCFBFAF7) : const Color(0xE8FBFAF7),
    LingferThemeKind.sepia =>
      solidFallback ? const Color(0xFCFBF5E6) : const Color(0xE8FBF5E6),
    LingferThemeKind.dark =>
      solidFallback ? const Color(0xFC1A1C21) : const Color(0xEC1A1C21),
  };

  /// High-contrast secondary reading ink for inline/parallel Chinese paragraph
  /// translations (`P3`: >= 8:1 contrast across Light/Sepia and 10.2:1 in Dark).
  static Color readerTranslationInk(LingferPalette palette) =>
      switch (palette.kind) {
        LingferThemeKind.light => const Color(0xFF444449),
        LingferThemeKind.sepia => const Color(0xFF544636),
        LingferThemeKind.dark => const Color(0xFFD0CEC8),
      };

  // Reader font size steps: 16 / 18 / 20 / 22 (default 18)
  static const List<double> readerFontSizes = <double>[16, 18, 20, 22];
  static const double defaultReaderFontSize = 18;
  static const double readerLineHeightPlain = 1.6;
  static const double readerLineHeightGlossed = 2.35;

  // UI font sizes
  static const double fontSizeGloss = 11;
  static const double fontSizeCaption = 13;
  static const double fontSizeBody = 17;
  static const double fontSizeCardTitle = 17;
  static const double fontSizePageTitle = 22;
  static const double fontSizeLargeTitle = 34;

  // Cover generated colors (6 low-saturation classic clothbound bookbinding hues)
  static const Color coverNavy = Color(0xFF162841);
  static const List<Color> clothCoverPalettes = <Color>[
    Color(0xFF1D3147), // Oxford Navy
    Color(0xFF243E36), // Cambridge Forest
    Color(0xFF4E262E), // Burgundy Wine
    Color(0xFF5B3A29), // Warm Terracotta
    Color(0xFF2F3640), // Slate Graphite
    Color(0xFF3D312A), // Walnut Espresso
  ];
  static const Color coverSpineHighlight = Color(0x26FFFFFF);
  static const Color coverSpineShadow = Color(0x33000000);
  static const Color coverBadgeBg = Color(0xBF141518);
  static const Color coverInk = Color(0xFFF7F5EF);
  static const Color coverInkMuted = Color(0xB3F7F5EF);
  static const Color scrim = Color(0x59000000);
  static const Color typographySheetScrim = Color(0x1F000000);
  static const Color toolbarBackdrop = Color(0xD9FFFFFF);
  static const Color toolbarBackdropDark = Color(0xD91E2024);

  // Phase E soft shadows, translucent capsule bar, and tinted icon badges
  static const Color lightCardShadowAmbient = Color(0x0E162841);
  static const Color lightCardShadowKey = Color(0x08162841);
  static const Color lightSubtleBorder = Color(0x08162841);
  static const Color darkCardShadow = Color(0x52000000);
  static const Color darkSubtleBorder = Color(0x12FFFFFF);
  static const Color buttonShadowLight = Color(0x29162841);
  static const Color navSurfaceLight = Color(0xDCFFFFFF);
  static const Color navSurfaceLightFallback = Color(0xF5FFFFFF);
  static const Color navSurfaceSepia = Color(0xDCFBF5E6);
  static const Color navSurfaceSepiaFallback = Color(0xF5FBF5E6);
  static const Color navSurfaceDark = Color(0xE0202329);
  static const Color navSurfaceDarkFallback = Color(0xF5202329);
  static const Color navShadowLight = Color(0x1F162841);
  static const Color navShadowDark = Color(0x85000000);
  static const Color brandTintLight = Color(0x14162841);
  static const Color brandPillLight = Color(0x1A162841);
  static const Color brandTintDark = Color(0x248FA8C8);
  static const Color brandPillDark = Color(0x2E8FA8C8);
  static const Color successTint = Color(0x1F2E7D4F);
  static const Color amberTint = Color(0x24C98A1B);
  static const Color dangerTint = Color(0x1AC53929);
  static const Color grabberColor = Color(0x61808088);

  // Phase F native PDF word tint & selected word highlight
  static const Color pdfWordTintLight = Color(0x1F3F6E9E);
  static const Color pdfWordTintDark = Color(0x2E3F6E9E);
  static const Color pdfWordSelectedFill = Color(0x38C98A1B);
  static const Color pdfPaperCanvas = Color(0xFFFFFFFF);

  // Motion
  static const Duration animationDuration = Duration(milliseconds: 200);
  static const Curve animationCurve = Curves.easeOutCubic;
}
