import 'dart:ui' show ImageFilter;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show ScaffoldMessenger, SnackBar, SnackBarBehavior;
import 'package:flutter/services.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';

/// Single-row flattened frosted selection capsule:
/// - Native PDF word-range: `[ 译文 | 导读 | 复制 | 框选 ]`
/// - Native PDF marquee box: `[ 译文 | 导读 | 复制 | × ]` (or `[ 识别中… | × ]`)
/// - Reflow text selection: `[ 译文 | 导读 | 复制 | 高亮 ]`
class SelectionFloatingCapsule extends StatelessWidget {
  const SelectionFloatingCapsule({
    required this.selectedText,
    required this.onTranslate,
    required this.onExplain,
    this.isHighlighted,
    this.onToggleHighlight,
    this.onEnterBoxSelect,
    this.isBoxSelectMode = false,
    this.isRecognizing = false,
    this.onStitchNextPage,
    this.isStitchingNextPage = false,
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
  final VoidCallback? onEnterBoxSelect;
  final bool isBoxSelectMode;
  final bool isRecognizing;
  final VoidCallback? onStitchNextPage;
  final bool isStitchingNextPage;
  final String? autoStitchedNotice;
  final VoidCallback? onUndoAutoStitch;
  final VoidCallback? onDismiss;

  Future<void> _handleCopy(BuildContext context) async {
    final trimmed = selectedText.trim();
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (trimmed.isNotEmpty) {
      await Clipboard.setData(ClipboardData(text: trimmed));
      HapticFeedback.selectionClick();
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(LingferStrings.copiedSelectedTextToast),
            behavior: SnackBarBehavior.floating,
            duration: Duration(milliseconds: 1400),
          ),
        );
    }
    onDismiss?.call();
  }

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
        _buildPrimaryCapsule(context, palette, isDark, bg),
        if (onStitchNextPage != null) ...<Widget>[
          const SizedBox(height: 6),
          _buildStitchButton(palette, bg),
        ],
        if (autoStitchedNotice != null) ...<Widget>[
          const SizedBox(height: 6),
          _buildAutoStitchNotice(palette, bg),
        ],
      ],
    );
  }

  Widget _buildPrimaryCapsule(
    BuildContext context,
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
            children: isRecognizing
                ? _buildRecognizingChildren(palette)
                : _buildActionChildren(context, palette),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildRecognizingChildren(LingferPalette palette) {
    return <Widget>[
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const CupertinoActivityIndicator(radius: 7),
            const SizedBox(width: 8),
            Text(
              LingferStrings.boxSelectRecognizing,
              style: TextStyle(
                color: palette.inkSecondary,
                fontSize: LingferTokens.fontSizeCaption + 1,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
      if (onDismiss != null) ...<Widget>[
        _VerticalHairline(color: palette.divider),
        _CapsuleActionBtn(label: '×', onTap: onDismiss!),
      ],
    ];
  }

  List<Widget> _buildActionChildren(
    BuildContext context,
    LingferPalette palette,
  ) {
    return <Widget>[
      _CapsuleActionBtn(
        label: LingferStrings.passageTranslationTab,
        onTap: onTranslate,
        primary: true,
      ),
      _VerticalHairline(color: palette.divider),
      _CapsuleActionBtn(
        label: LingferStrings.aiPassageGuide,
        onTap: onExplain,
      ),
      _VerticalHairline(color: palette.divider),
      _CapsuleActionBtn(
        label: LingferStrings.copyText,
        onTap: () => _handleCopy(context),
      ),
      if (isBoxSelectMode && onDismiss != null) ...<Widget>[
        _VerticalHairline(color: palette.divider),
        _CapsuleActionBtn(
          label: '×',
          onTap: onDismiss!,
          muted: true,
        ),
      ] else if (onEnterBoxSelect != null) ...<Widget>[
        _VerticalHairline(color: palette.divider),
        _CapsuleActionBtn(
          label: LingferStrings.boxSelectPdf,
          onTap: onEnterBoxSelect!,
        ),
      ] else if (onToggleHighlight != null) ...<Widget>[
        _VerticalHairline(color: palette.divider),
        _CapsuleActionBtn(
          label: (isHighlighted ?? false)
              ? LingferStrings.removeHighlight
              : '高亮',
          onTap: () {
            onToggleHighlight!();
            onDismiss?.call();
          },
        ),
      ],
    ];
  }

  Widget _buildAutoStitchNotice(LingferPalette palette, Color bg) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onUndoAutoStitch,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 310),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: palette.brand.withValues(alpha: 0.28)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Flexible(
                child: Text(
                  '✓ ${autoStitchedNotice!}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: palette.brand,
                    fontSize: LingferTokens.fontSizeGloss,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '×',
                style: TextStyle(
                  color: palette.inkSecondary,
                  fontSize: LingferTokens.fontSizeCaption,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStitchButton(LingferPalette palette, Color bg) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: isStitchingNextPage ? null : onStitchNextPage,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: palette.brand.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (isStitchingNextPage) ...<Widget>[
              const CupertinoActivityIndicator(radius: 6),
              const SizedBox(width: 6),
            ],
            Text(
              '＋ ${LingferStrings.stitchNextPageFirstPara}',
              style: TextStyle(
                color: palette.brand,
                fontSize: LingferTokens.fontSizeCaption,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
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
    this.muted = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool primary;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        child: Text(
          label,
          style: TextStyle(
            color: primary
                ? palette.brand
                : (muted ? palette.inkSecondary : palette.ink),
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
