import 'dart:ui' show ImageFilter;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../domain/reading_mode.dart';
import 'reader_toolbar_pills.dart';

export 'reader_toolbar_pills.dart'
    show PdfModeTogglePill, ReadingModeCapsuleButton;

const MethodChannel _kReaderIosAccChannel = MethodChannel(
  'lingfer/ios_accessibility',
);

/// Floating reader top and bottom toolbars (`P3 · 阅读时让工具退到内容之后`).
///
/// - Zero GPU `BackdropFilter` layers and zero semantics nodes when hidden
///   (`!visible && _ctrl.isDismissed -> SizedBox.shrink()`);
/// - Restrained theme-matched translucent material (`sigma: 12`, with solid
///   fallback under Reduce Transparency / High Contrast) ONLY while summoned;
/// - Overlays strictly in `Stack` with landscape-slim padding so summoning or
///   dismissing never shifts a single pixel of body text (`正文区域保持稳定`).
class ReaderToolbarOverlay extends StatefulWidget {
  const ReaderToolbarOverlay({
    required this.visible,
    required this.bookTitle,
    required this.progressPercent,
    required this.glossEnabled,
    required this.onBack,
    required this.onOpenToc,
    required this.onOpenTypography,
    required this.onToggleGloss,
    this.readingMode = ReadingMode.reading,
    this.isNativePdfView = false,
    this.showGlossToggle = true,
    this.isEnglishLanguage = true,
    this.onReadingModeChanged,
    this.trailingAction,
    super.key,
  });

  final bool visible;
  final bool glossEnabled;
  final bool isNativePdfView;
  final bool showGlossToggle;
  final bool isEnglishLanguage;
  final String bookTitle;
  final double progressPercent;
  final VoidCallback onBack;
  final VoidCallback onOpenToc;
  final VoidCallback onOpenTypography;
  final VoidCallback onToggleGloss;
  final ReadingMode readingMode;
  final ValueChanged<ReadingMode>? onReadingModeChanged;
  final Widget? trailingAction;

  @override
  State<ReaderToolbarOverlay> createState() => _ReaderToolbarOverlayState();
}

class _ReaderToolbarOverlayState extends State<ReaderToolbarOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _fade;
  late final Animation<Offset> _topSlide;
  late final Animation<Offset> _bottomSlide;
  bool _iosReduceTransparency = false;

  @override
  void initState() {
    super.initState();
    _ctrl =
        AnimationController(
          vsync: this,
          duration: LingferTokens.animationDuration,
          value: widget.visible ? 1.0 : 0.0,
        )..addStatusListener((_) {
          if (mounted) setState(() {});
        });
    final curved = CurvedAnimation(
      parent: _ctrl,
      curve: LingferTokens.animationCurve,
      reverseCurve: Curves.easeInCubic,
    );
    _fade = curved;
    _topSlide = Tween<Offset>(
      begin: const Offset(0, -0.14),
      end: Offset.zero,
    ).animate(curved);
    _bottomSlide = Tween<Offset>(
      begin: const Offset(0, 0.14),
      end: Offset.zero,
    ).animate(curved);
    _queryIosReduceTransparency();
  }

  Future<void> _queryIosReduceTransparency() async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return;
    try {
      final res = await _kReaderIosAccChannel.invokeMethod<bool>(
        'isReduceTransparencyEnabled',
      );
      if (mounted && res != null && res != _iosReduceTransparency) {
        setState(() => _iosReduceTransparency = res);
      }
    } catch (_) {
      // Headless tests do not register UIKit channels.
    }
  }

  @override
  void didUpdateWidget(covariant ReaderToolbarOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.visible != widget.visible) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _ctrl.value = widget.visible ? 1.0 : 0.0;
      } else if (widget.visible) {
        _ctrl.forward();
      } else {
        _ctrl.reverse();
      }
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Widget _buildTopBar(
    LingferPalette palette,
    Color surfaceColor,
    bool solidFallback,
    bool isLandscape,
  ) {
    final actions = <Widget>[
      if (!widget.isNativePdfView && widget.onReadingModeChanged != null)
        ReadingModeCapsuleButton(
          mode: widget.readingMode,
          allowStudyMode: widget.isEnglishLanguage,
          onSelected: widget.onReadingModeChanged!,
        ),
      ?widget.trailingAction,
    ];
    final padding = MediaQuery.paddingOf(context);
    final available = MediaQuery.sizeOf(context).width - padding.horizontal;
    final split =
        actions.length > 1 &&
        available < (385 + MediaQuery.textScalerOf(context).scale(18) * 2);
    return _RestrainedMaterialBar(
      key: const Key('reader_top_toolbar_surface'),
      backdropColor: surfaceColor,
      solidFallback: solidFallback,
      borderSide: Border(
        bottom: BorderSide(color: palette.divider, width: 0.8),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: LingferTokens.space16,
            vertical: isLandscape ? 0 : 4,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: <Widget>[
                  CupertinoButton(
                    key: const Key('reader_toolbar_back_button'),
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(48, 48),
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      widget.onBack();
                    },
                    child: Icon(
                      CupertinoIcons.chevron_back,
                      semanticLabel: '返回',
                      color: palette.ink,
                    ),
                  ),
                  const SizedBox(width: LingferTokens.space8),
                  Expanded(
                    child: Text(
                      widget.bookTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: LingferTokens.editorialHeadingFontFor(
                          widget.bookTitle,
                        ),
                        fontFamilyFallback: LingferTokens.displaySerifFallback,
                        color: palette.ink,
                        fontSize: LingferTokens.fontSizeCardTitle,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (!split) ...actions,
                  CupertinoButton(
                    key: const Key('reader_toolbar_toc_button'),
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(48, 48),
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      widget.onOpenToc();
                    },
                    child: Icon(
                      CupertinoIcons.list_bullet,
                      semanticLabel: '目录与书签',
                      color: palette.ink,
                    ),
                  ),
                ],
              ),
              if (split)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: actions,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBottomBar(
    LingferPalette palette,
    Color surfaceColor,
    bool solidFallback,
    bool isLandscape,
  ) {
    final pct = widget.progressPercent.clamp(0.0, 1.0);
    return _RestrainedMaterialBar(
      key: const Key('reader_bottom_toolbar_surface'),
      backdropColor: surfaceColor,
      solidFallback: solidFallback,
      borderSide: Border(top: BorderSide(color: palette.divider, width: 0.8)),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: LingferTokens.space24,
            vertical: isLandscape ? 2 : 6,
          ),
          child: Row(
            children: <Widget>[
              Semantics(
                button: true,
                label: LingferStrings.typographyPanelTitle,
                excludeSemantics: true,
                onTap: widget.onOpenTypography,
                child: CupertinoButton(
                  key: const Key('reader_toolbar_typography_button'),
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(48, 48),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    widget.onOpenTypography();
                  },
                  child: Text(
                    'Aa',
                    style: TextStyle(
                      fontFamily: LingferTokens.bodySerifFamily,
                      color: palette.ink,
                      fontSize: LingferTokens.fontSizeCardTitle,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: LingferTokens.space16),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(LingferTokens.space4),
                  child: Container(
                    height: 4.5,
                    color: LingferTokens.segmentedTrackColor(palette),
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: pct,
                      heightFactor: 1.0,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: palette.brand,
                          borderRadius: BorderRadius.circular(
                            LingferTokens.space4,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: LingferTokens.space12),
              Text(
                '${(pct * 100).round()}%',
                style: TextStyle(
                  color: palette.inkSecondary,
                  fontSize: LingferTokens.fontSizeCaption,
                  fontWeight: FontWeight.w500,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
              if (widget.showGlossToggle) ...<Widget>[
                const SizedBox(width: LingferTokens.space16),
                CupertinoButton(
                  key: const Key('reader_toolbar_gloss_button'),
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(48, 48),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    widget.onToggleGloss();
                  },
                  child: Icon(
                    widget.glossEnabled
                        ? CupertinoIcons.captions_bubble_fill
                        : CupertinoIcons.captions_bubble,
                    semanticLabel: widget.glossEnabled ? '隐藏轻注释' : '显示轻注释',
                    color: widget.glossEnabled
                        ? palette.brand
                        : palette.inkSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.visible && _ctrl.isDismissed) {
      return const SizedBox.shrink();
    }

    final palette = LingferAppTheme.paletteOf(context);
    final mqSize = MediaQuery.sizeOf(context);
    final isLandscape = mqSize.width > mqSize.height && mqSize.height < 480;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final solidFallback =
        _iosReduceTransparency ||
        MediaQuery.highContrastOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    final surfaceColor = LingferTokens.readerToolbarSurface(
      palette,
      solidFallback: solidFallback,
    );

    final topBar = _buildTopBar(
      palette,
      surfaceColor,
      solidFallback,
      isLandscape,
    );
    final bottomBar = _buildBottomBar(
      palette,
      surfaceColor,
      solidFallback,
      isLandscape,
    );

    return ExcludeSemantics(
      excluding: !widget.visible,
      child: IgnorePointer(
        ignoring: !widget.visible,
        child: FadeTransition(
          opacity: _fade,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              reduceMotion
                  ? topBar
                  : SlideTransition(position: _topSlide, child: topBar),
              reduceMotion
                  ? bottomBar
                  : SlideTransition(position: _bottomSlide, child: bottomBar),
            ],
          ),
        ),
      ),
    );
  }
}

class _RestrainedMaterialBar extends StatelessWidget {
  const _RestrainedMaterialBar({
    required this.backdropColor,
    required this.solidFallback,
    required this.borderSide,
    required this.child,
    super.key,
  });

  final Color backdropColor;
  final bool solidFallback;
  final Border borderSide;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final surface = Container(
      decoration: BoxDecoration(color: backdropColor, border: borderSide),
      child: child,
    );
    if (solidFallback) return surface;
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: surface,
      ),
    );
  }
}
