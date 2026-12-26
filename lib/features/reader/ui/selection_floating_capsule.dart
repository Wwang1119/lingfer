import 'dart:ui' show ImageFilter;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart'
    show ScaffoldMessenger, SnackBar, SnackBarBehavior;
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
  final VoidCallback? onDismiss;

  Future<void> _handleCopy(BuildContext context) async {
    final trimmed = selectedText.trim();
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (trimmed.isNotEmpty) {
      try {
        await Clipboard.setData(ClipboardData(text: trimmed));
      } on PlatformException {
        if (context.mounted) {
          messenger?.showSnackBar(
            const SnackBar(content: Text(LingferReaderStrings.copyFailed)),
          );
        }
        return;
      }
      if (!context.mounted) return;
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
    final solidFallback =
        MediaQuery.highContrastOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    final bg = switch (palette.kind) {
      LingferThemeKind.light => LingferTokens.navSurfaceLightFallback,
      LingferThemeKind.sepia => LingferTokens.navSurfaceSepiaFallback,
      LingferThemeKind.dark => LingferTokens.navSurfaceDarkFallback,
    };
    return _buildPrimaryCapsule(context, palette, isDark, bg, solidFallback);
  }

  Widget _buildPrimaryCapsule(
    BuildContext context,
    LingferPalette palette,
    bool isDark,
    Color bg,
    bool solidFallback,
  ) {
    final body = Container(
      height: 50,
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
        children:
            isRecognizing || (isBoxSelectMode && selectedText.trim().isEmpty)
            ? _buildRecognitionStatus(palette)
            : [
                for (final item in _buildActionChildren(context, palette))
                  if (item is _CapsuleActionBtn)
                    Flexible(flex: item.label.length.clamp(2, 4), child: item)
                  else
                    item,
              ],
      ),
    );
    if (solidFallback) return body;
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: body,
      ),
    );
  }

  List<Widget> _buildRecognitionStatus(LingferPalette palette) {
    return [
      Flexible(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: LingferTokens.space8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isRecognizing) ...[
                const CupertinoActivityIndicator(radius: 7),
                const SizedBox(width: LingferTokens.space8),
              ],
              Flexible(
                child: Semantics(
                  liveRegion: true,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      isRecognizing
                          ? LingferStrings.boxSelectRecognizing
                          : LingferReaderStrings.emptyBox,
                      style: TextStyle(
                        color: palette.inkSecondary,
                        fontSize: LingferTokens.fontSizeCaption + 1,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      if (!isRecognizing && onEnterBoxSelect != null) ...[
        _VerticalHairline(color: palette.divider),
        Flexible(
          child: _CapsuleActionBtn(
            label: LingferReaderStrings.reselect,
            onTap: onEnterBoxSelect!,
            primary: true,
          ),
        ),
      ],
      if (onDismiss != null) ...[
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
      _CapsuleActionBtn(label: LingferStrings.aiPassageGuide, onTap: onExplain),
      _VerticalHairline(color: palette.divider),
      _CapsuleActionBtn(
        label: LingferStrings.copyText,
        onTap: () => _handleCopy(context),
      ),
      if (isBoxSelectMode && onDismiss != null) ...<Widget>[
        _VerticalHairline(color: palette.divider),
        _CapsuleActionBtn(label: '×', onTap: onDismiss!, muted: true),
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
    return Semantics(
      button: true,
      label: label == '×' ? LingferStrings.close : label,
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Center(
            widthFactor: 1,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  color: primary
                      ? palette.brand
                      : (muted ? palette.inkSecondary : palette.ink),
                  fontSize: LingferTokens.fontSizeCaption + 1,
                  fontWeight: primary ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
            ),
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
