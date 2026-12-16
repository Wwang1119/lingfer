import 'package:flutter/cupertino.dart';

import '../../../app/strings.dart';
import '../../../app/theme/tokens.dart';
import '../domain/pdf_continuous_zoom_controller.dart';

/// Page-zoom stepper and `切换重排` shortcut shown at the top of the reader `Aa`
/// panel when viewing Original PDF (`R1`).
class PdfOriginalZoomRow extends StatelessWidget {
  const PdfOriginalZoomRow({
    required this.zoomBridge,
    required this.palette,
    this.onSwitchToReflow,
    super.key,
  });

  final PdfViewZoomBridge zoomBridge;
  final LingferPalette palette;
  final VoidCallback? onSwitchToReflow;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: zoomBridge,
      builder: (context, _) {
        final pct = (zoomBridge.scale * 100).round();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Text(
                  LingferStrings.pdfPageZoomLabel,
                  style: TextStyle(
                    color: palette.inkSecondary,
                    fontSize: LingferTokens.fontSizeCaption,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (onSwitchToReflow != null)
                  _SwitchToReflowPill(
                    palette: palette,
                    onTap: onSwitchToReflow!,
                  ),
              ],
            ),
            const SizedBox(height: LingferTokens.space8),
            _ZoomStepperBox(zoomBridge: zoomBridge, pct: pct, palette: palette),
          ],
        );
      },
    );
  }
}

class _SwitchToReflowPill extends StatelessWidget {
  const _SwitchToReflowPill({required this.palette, required this.onTap});

  final LingferPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: const Key('pdf_aa_switch_reflow'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: LingferTokens.space12,
          vertical: LingferTokens.space4,
        ),
        decoration: BoxDecoration(
          color: palette.brand.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(LingferTokens.cardRadius),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              LingferStrings.pdfSwitchToReflow,
              style: TextStyle(
                color: palette.brand,
                fontSize: LingferTokens.fontSizeCaption,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: LingferTokens.space4),
            Icon(CupertinoIcons.chevron_right, size: 12, color: palette.brand),
          ],
        ),
      ),
    );
  }
}

class _ZoomStepperBox extends StatelessWidget {
  const _ZoomStepperBox({
    required this.zoomBridge,
    required this.pct,
    required this.palette,
  });

  final PdfViewZoomBridge zoomBridge;
  final int pct;
  final LingferPalette palette;

  @override
  Widget build(BuildContext context) {
    final canOut = zoomBridge.canZoomOut;
    final canIn = zoomBridge.canZoomIn;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: LingferTokens.space8,
        vertical: LingferTokens.space4,
      ),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(LingferTokens.space12),
        border: Border.all(color: palette.divider),
      ),
      child: Row(
        children: <Widget>[
          _ZoomIconButton(
            buttonKey: const Key('pdf_aa_zoom_out'),
            icon: CupertinoIcons.minus,
            semanticsLabel: LingferStrings.zoomOutPageSemantics,
            enabled: canOut,
            palette: palette,
            onTap: canOut ? () => zoomBridge.stepScale(-0.25) : null,
          ),
          Expanded(
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    '$pct%',
                    key: const Key('pdf_aa_zoom_percent'),
                    style: TextStyle(
                      color: palette.ink,
                      fontSize: LingferTokens.fontSizeBody - 1,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (canOut) ...<Widget>[
                    const SizedBox(width: LingferTokens.space8),
                    GestureDetector(
                      key: const Key('pdf_aa_zoom_reset'),
                      behavior: HitTestBehavior.opaque,
                      onTap: zoomBridge.resetScale,
                      child: Text(
                        LingferStrings.pdfResetZoom,
                        style: TextStyle(
                          color: palette.brand,
                          fontSize: LingferTokens.fontSizeCaption,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          _ZoomIconButton(
            buttonKey: const Key('pdf_aa_zoom_in'),
            icon: CupertinoIcons.plus,
            semanticsLabel: LingferStrings.zoomInPageSemantics,
            enabled: canIn,
            palette: palette,
            onTap: canIn ? () => zoomBridge.stepScale(0.25) : null,
          ),
        ],
      ),
    );
  }
}

class _ZoomIconButton extends StatelessWidget {
  const _ZoomIconButton({
    required this.buttonKey,
    required this.icon,
    required this.semanticsLabel,
    required this.enabled,
    required this.palette,
    required this.onTap,
  });

  final Key buttonKey;
  final IconData icon;
  final String semanticsLabel;
  final bool enabled;
  final LingferPalette palette;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      key: buttonKey,
      button: true,
      enabled: enabled,
      label: semanticsLabel,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 36,
          child: Icon(
            icon,
            size: 16,
            color: enabled
                ? palette.ink
                : palette.inkSecondary.withValues(alpha: 0.35),
          ),
        ),
      ),
    );
  }
}
