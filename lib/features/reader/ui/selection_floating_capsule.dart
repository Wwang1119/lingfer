import 'dart:ui' show ImageFilter;

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';

/// Compact frosted selection capsule (`[译文] [导读] [⋯]`) used across both
/// reflow `SelectionArea` and native PDF selection (`Stage G2`, Section 5.1 & 5.2).
class SelectionFloatingCapsule extends StatefulWidget {
  const SelectionFloatingCapsule({
    required this.selectedText,
    required this.onTranslate,
    required this.onExplain,
    this.isHighlighted,
    this.onToggleHighlight,
    this.onSelectWholeParagraph,
    this.onEnterBoxSelect,
    this.onSwitchToOcr,
    this.isUsingOcr = false,
    this.onStitchNextPage,
    this.autoStitchedNotice,
    this.onUndoAutoStitch,
    this.onDismiss,
    super.key,
  });

  final String selectedText;
  final VoidCallback onTranslate;
  final VoidCallback onExplain;
  final bool? isHighlighted;
  final VoidCallback? onToggleHighlight;
  final VoidCallback? onSelectWholeParagraph;
  final VoidCallback? onEnterBoxSelect;
  final VoidCallback? onSwitchToOcr;
  final bool isUsingOcr;
  final VoidCallback? onStitchNextPage;
  final String? autoStitchedNotice;
  final VoidCallback? onUndoAutoStitch;
  final VoidCallback? onDismiss;

  @override
  State<SelectionFloatingCapsule> createState() =>
      _SelectionFloatingCapsuleState();
}

class _SelectionFloatingCapsuleState extends State<SelectionFloatingCapsule> {
  bool _overflowOpen = false;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final isDark = palette.brightness == Brightness.dark;
    final bg = isDark
        ? LingferTokens.navSurfaceDarkFallback
        : LingferTokens.navSurfaceLightFallback;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _buildPrimaryCapsule(palette, isDark, bg),
        if (_overflowOpen) ...<Widget>[
          const SizedBox(height: 6),
          _buildOverflowTray(palette, isDark, bg),
        ],
        if (widget.onStitchNextPage != null) ...<Widget>[
          const SizedBox(height: 6),
          _buildStitchButton(palette, bg),
        ],
        if (widget.autoStitchedNotice != null) ...<Widget>[
          const SizedBox(height: 6),
          _buildAutoStitchNotice(palette, bg),
        ],
      ],
    );
  }

  Widget _buildPrimaryCapsule(
    LingferPalette palette,
    bool isDark,
    Color bg,
  ) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: isDark
                  ? LingferTokens.darkSubtleBorder
                  : LingferTokens.lightSubtleBorder,
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: isDark
                    ? LingferTokens.navShadowDark
                    : LingferTokens.navShadowLight,
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _CapsuleActionBtn(
                label: LingferStrings.passageTranslationTab,
                onTap: widget.onTranslate,
                primary: true,
              ),
              _VerticalHairline(color: palette.divider),
              _CapsuleActionBtn(
                label: LingferStrings.aiPassageGuide,
                onTap: widget.onExplain,
              ),
              _VerticalHairline(color: palette.divider),
              _CapsuleActionBtn(
                label: '⋯',
                onTap: () => setState(() => _overflowOpen = !_overflowOpen),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOverflowTray(
    LingferPalette palette,
    bool isDark,
    Color bg,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? LingferTokens.darkSubtleBorder
              : LingferTokens.lightSubtleBorder,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: isDark
                ? LingferTokens.navShadowDark
                : LingferTokens.navShadowLight,
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Wrap(
        spacing: 4,
        children: <Widget>[
          if (widget.onSelectWholeParagraph != null)
            _CapsuleActionBtn(
              label: LingferStrings.wholeParagraphAction,
              onTap: () {
                setState(() => _overflowOpen = false);
                widget.onSelectWholeParagraph!();
              },
            ),
          if (widget.onToggleHighlight != null)
            _CapsuleActionBtn(
              label: (widget.isHighlighted ?? false)
                  ? LingferStrings.removeHighlight
                  : LingferStrings.highlightParagraph,
              onTap: () {
                setState(() => _overflowOpen = false);
                widget.onToggleHighlight!();
              },
            ),
          _CapsuleActionBtn(
            label: LingferStrings.copyText,
            onTap: () async {
              if (widget.selectedText.trim().isNotEmpty) {
                await Clipboard.setData(
                  ClipboardData(text: widget.selectedText.trim()),
                );
              }
              setState(() => _overflowOpen = false);
              widget.onDismiss?.call();
            },
          ),
          if (widget.onEnterBoxSelect != null)
            _CapsuleActionBtn(
              label: '⬚ ${LingferStrings.boxSelectPdf}',
              onTap: () {
                setState(() => _overflowOpen = false);
                widget.onEnterBoxSelect!();
              },
            ),
          if (widget.onSwitchToOcr != null && !widget.isUsingOcr)
            _CapsuleActionBtn(
              label: LingferStrings.switchToOcrResult,
              onTap: () {
                setState(() => _overflowOpen = false);
                widget.onSwitchToOcr!();
              },
            ),
        ],
      ),
    );
  }

  Widget _buildAutoStitchNotice(LingferPalette palette, Color bg) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onUndoAutoStitch,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: palette.divider),
        ),
        child: Text(
          '${widget.autoStitchedNotice!}  ×',
          style: TextStyle(
            color: palette.inkSecondary,
            fontSize: LingferTokens.fontSizeGloss,
          ),
        ),
      ),
    );
  }

  Widget _buildStitchButton(LingferPalette palette, Color bg) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onStitchNextPage,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: palette.brand.withValues(alpha: 0.3)),
        ),
        child: Text(
          '＋ ${LingferStrings.stitchNextPageFirstPara}',
          style: TextStyle(
            color: palette.brand,
            fontSize: LingferTokens.fontSizeCaption,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _CapsuleActionBtn extends StatelessWidget {
  const _CapsuleActionBtn({
    required this.label,
    required this.onTap,
    this.primary = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Text(
          label,
          style: TextStyle(
            color: primary ? palette.brand : palette.ink,
            fontSize: LingferTokens.fontSizeCaption + 1,
            fontWeight: primary ? FontWeight.w700 : FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _VerticalHairline extends StatelessWidget {
  const _VerticalHairline({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(width: 1, height: 18, color: color);
  }
}
