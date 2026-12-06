import 'dart:ui' show ImageFilter;

import 'package:flutter/cupertino.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';

/// Floating reader top and bottom toolbars — the single blurred overlay
/// surface permitted by `docs/PLAN.md` Section 5.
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
    this.trailingAction,
    super.key,
  });

  final bool visible;
  final String bookTitle;
  final double progressPercent;
  final bool glossEnabled;
  final VoidCallback onBack;
  final VoidCallback onOpenToc;
  final VoidCallback onOpenTypography;
  final VoidCallback onToggleGloss;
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
                      CupertinoButton(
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
                      const SizedBox(width: LingferTokens.space16),
                      CupertinoButton(
                        padding: EdgeInsets.zero,
                        onPressed: onToggleGloss,
                        child: Icon(
                          glossEnabled
                              ? CupertinoIcons.captions_bubble_fill
                              : CupertinoIcons.captions_bubble,
                          color:
                              glossEnabled ? palette.brand : palette.inkSecondary,
                        ),
                      ),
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
