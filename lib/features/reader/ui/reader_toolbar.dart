import 'dart:ui' show ImageFilter;

import 'package:flutter/cupertino.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../domain/reading_mode.dart';

/// Floating reader top and bottom toolbars (`docs/PLAN.md` Section 5 & `Stage G1`).
class ReaderToolbarOverlay extends StatelessWidget {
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

  final bool visible, glossEnabled, isNativePdfView, showGlossToggle, isEnglishLanguage;
  final String bookTitle;
  final double progressPercent;
  final VoidCallback onBack, onOpenToc, onOpenTypography, onToggleGloss;
  final ReadingMode readingMode;
  final ValueChanged<ReadingMode>? onReadingModeChanged;
  final Widget? trailingAction;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final backdropColor = palette.brightness == Brightness.dark
        ? LingferTokens.toolbarBackdropDark
        : LingferTokens.toolbarBackdrop;

    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedOpacity(
        duration: LingferTokens.animationDuration,
        curve: LingferTokens.animationCurve,
        opacity: visible ? 1.0 : 0.0,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            _BlurredBar(
              backdropColor: backdropColor,
              borderSide: Border(bottom: BorderSide(color: palette.divider)),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: LingferTokens.space16,
                    vertical: LingferTokens.space8,
                  ),
                  child: Row(
                    children: <Widget>[
                      CupertinoButton(
                        padding: EdgeInsets.zero,
                        onPressed: onBack,
                        child: Icon(
                          CupertinoIcons.chevron_back,
                          color: palette.ink,
                        ),
                      ),
                      const SizedBox(width: LingferTokens.space8),
                      Expanded(
                        child: Text(
                          bookTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: palette.ink,
                            fontSize: LingferTokens.fontSizeCardTitle,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (!isNativePdfView && onReadingModeChanged != null)
                        ReadingModeCapsuleButton(
                          mode: readingMode,
                          allowStudyMode: isEnglishLanguage,
                          onSelected: onReadingModeChanged!,
                        ),
                      ?trailingAction,
                      CupertinoButton(
                        padding: EdgeInsets.zero,
                        onPressed: onOpenToc,
                        child: Icon(
                          CupertinoIcons.list_bullet,
                          color: palette.ink,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            _BlurredBar(
              backdropColor: backdropColor,
              borderSide: Border(top: BorderSide(color: palette.divider)),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: LingferTokens.space24,
                    vertical: LingferTokens.space12,
                  ),
                  child: Row(
                    children: <Widget>[
                      Semantics(
                        button: true,
                        label: LingferStrings.typographyPanelTitle,
                        excludeSemantics: true,
                        child: CupertinoButton(
                          padding: EdgeInsets.zero,
                          onPressed: onOpenTypography,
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
                          borderRadius:
                              BorderRadius.circular(LingferTokens.space4),
                          child: Container(
                            height: LingferTokens.space4,
                            color: palette.divider,
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: progressPercent.clamp(0.0, 1.0),
                              child: Container(color: palette.brand),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: LingferTokens.space12),
                      Text(
                        '${(progressPercent.clamp(0.0, 1.0) * 100).round()}%',
                        style: TextStyle(
                          color: palette.inkSecondary,
                          fontSize: LingferTokens.fontSizeCaption,
                        ),
                      ),
                      if (showGlossToggle) ...<Widget>[
                        const SizedBox(width: LingferTokens.space16),
                        CupertinoButton(
                          padding: EdgeInsets.zero,
                          onPressed: onToggleGloss,
                          child: Icon(
                            glossEnabled
                                ? CupertinoIcons.captions_bubble_fill
                                : CupertinoIcons.captions_bubble,
                            color: glossEnabled
                                ? palette.brand
                                : palette.inkSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact segmented switch in the reader top bar toggling PDF Original vs Reflow (`Phase F`).
class PdfModeTogglePill extends StatelessWidget {
  const PdfModeTogglePill({
    required this.isOriginalLayout,
    required this.onChanged,
    super.key,
  });

  final bool isOriginalLayout;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: LingferTokens.space4),
      child: CupertinoSlidingSegmentedControl<bool>(
        groupValue: isOriginalLayout,
        children: const <bool, Widget>{
          true: Padding(
            padding: EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              LingferStrings.pdfModeOriginal,
              style: TextStyle(fontSize: LingferTokens.fontSizeCaption),
            ),
          ),
          false: Padding(
            padding: EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              LingferStrings.pdfModeReflow,
              style: TextStyle(fontSize: LingferTokens.fontSizeCaption),
            ),
          ),
        },
        onValueChanged: (val) {
          if (val != null) onChanged(val);
        },
      ),
    );
  }
}

/// Top-bar capsule showing active [ReadingMode] (`学习 / 阅读 / 对照`), opening
/// a three-option picker sheet on tap (`Stage G1`, Section 3.3).
class ReadingModeCapsuleButton extends StatelessWidget {
  const ReadingModeCapsuleButton({
    required this.mode,
    required this.onSelected,
    this.allowStudyMode = true,
    super.key,
  });

  final ReadingMode mode;
  final ValueChanged<ReadingMode> onSelected;
  final bool allowStudyMode;

  ReadingMode get _effectiveMode =>
      (!allowStudyMode && mode == ReadingMode.study)
          ? ReadingMode.reading
          : mode;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final bg = palette.brightness == Brightness.dark
        ? LingferTokens.brandTintDark
        : LingferTokens.brandTintLight;

    return Padding(
      padding: const EdgeInsets.only(right: LingferTokens.space4),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _showModeSheet(context),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                _effectiveMode.labelZh,
                style: TextStyle(
                  color: palette.brand,
                  fontSize: LingferTokens.fontSizeCaption,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 3),
              Icon(
                CupertinoIcons.chevron_down,
                size: 11,
                color: palette.brand,
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showModeSheet(BuildContext context) {
    final modes = <ReadingMode>[
      if (allowStudyMode) ReadingMode.study,
      ReadingMode.reading,
      ReadingMode.parallel,
    ];
    LingferBottomSheetShell.show<void>(
      context: context,
      builder: (sheetCtx) {
        final p = LingferAppTheme.paletteOf(sheetCtx);
        return LingferBottomSheetShell(
          title: '选择阅读模式',
          maxHeightFactor: 0.56,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              CupertinoSlidingSegmentedControl<ReadingMode>(
                groupValue: _effectiveMode,
                children: <ReadingMode, Widget>{
                  for (final m in modes)
                    m: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(m.labelZh),
                    ),
                },
                onValueChanged: (next) {
                  if (next != null) {
                    Navigator.of(sheetCtx).pop();
                    onSelected(next);
                  }
                },
              ),
              const SizedBox(height: LingferTokens.space16),
              for (final m in modes)
                Padding(
                  padding: const EdgeInsets.only(bottom: LingferTokens.space8),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      Navigator.of(sheetCtx).pop();
                      onSelected(m);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: LingferTokens.space12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: m == _effectiveMode
                            ? p.brand.withValues(alpha: 0.08)
                            : p.background,
                        borderRadius:
                            BorderRadius.circular(LingferTokens.space8),
                        border: Border.all(
                          color: m == _effectiveMode
                              ? p.brand.withValues(alpha: 0.35)
                              : p.divider,
                        ),
                      ),
                      child: Text(
                        '${m.labelZh}：${LingferStrings.readingModeHint(m.storageKey)}',
                        style: TextStyle(
                          color: m == _effectiveMode ? p.brand : p.inkSecondary,
                          fontSize: LingferTokens.fontSizeCaption,
                          fontWeight: m == _effectiveMode
                              ? FontWeight.w600
                              : FontWeight.w400,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _BlurredBar extends StatelessWidget {
  const _BlurredBar({
    required this.backdropColor,
    required this.borderSide,
    required this.child,
  });

  final Color backdropColor;
  final Border borderSide;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          decoration: BoxDecoration(
            color: backdropColor,
            border: borderSide,
          ),
          child: child,
        ),
      ),
    );
  }
}
