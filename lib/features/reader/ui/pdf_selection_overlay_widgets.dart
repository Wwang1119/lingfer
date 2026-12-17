import 'dart:math' as math;

import 'package:flutter/cupertino.dart';

import '../../../app/strings.dart';
import '../../../app/theme/tokens.dart';
import '../../importer/domain/pdf_page_layout.dart';
import '../domain/pdf_crop_ocr_helper.dart';
import '../domain/pdf_selection_state.dart';
import 'selection_floating_capsule.dart';

/// Top floating hint shown when user enters `框选` (`marqueeArmed`) before drawing a box.
class PdfArmedMarqueeBanner extends StatelessWidget {
  const PdfArmedMarqueeBanner({
    required this.palette,
    required this.onCancel,
    super.key,
  });

  final LingferPalette palette;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final isDark = palette.brightness == Brightness.dark;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onCancel,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isDark
              ? LingferTokens.navSurfaceDarkFallback
              : LingferTokens.navSurfaceLightFallback,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: palette.brand.withValues(alpha: 0.3)),
        ),
        child: Text(
          '${LingferStrings.boxSelectArmedHint}  ×',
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

/// Unscaled 1x floating selection capsule centered within the visible horizontal viewport window
/// of a document-zoomed PDF page (`V2.7.0` continuous document zoom).
class PdfUnscaledCapsuleLayer extends StatelessWidget {
  const PdfUnscaledCapsuleLayer({
    required this.pageSize,
    required this.visibleLeftInPage,
    required this.visibleTopInPage,
    required this.visibleWidth,
    required this.layout,
    required this.selection,
    required this.onPassageSelected,
    required this.onEnterBoxSelect,
    required this.onDismiss,
    super.key,
  });

  final Size pageSize;
  final double visibleLeftInPage;
  final double visibleTopInPage;
  final double visibleWidth;
  final PdfPageLayoutData? layout;
  final PdfPageSelectionState selection;
  final void Function(String selectedText, {required bool openGuideTab})
      onPassageSelected;
  final VoidCallback onEnterBoxSelect;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final clampedLeft =
        visibleLeftInPage.clamp(0.0, math.max(0.0, pageSize.width - 80.0));
    final availW =
        math.max(120.0, math.min(visibleWidth, pageSize.width - clampedLeft));
    final baseTop = PdfCropOcrHelper.computeZoomedCapsuleTopOffset(
      pageSize: pageSize,
      zoomScale: 1.0,
      zoomTranslateY: -visibleTopInPage,
      layout: layout,
      rangeStart: selection.rangeStart,
      marqueeNorm: selection.marqueeNorm,
    );
    final maxTop = math.max(8.0, pageSize.height - 60.0);
    final pageLocalTop = (baseTop + visibleTopInPage).clamp(8.0, maxTop);
    return Positioned(
      left: clampedLeft + 8,
      width: math.max(104.0, availW - 16),
      top: pageLocalTop,
      child: Center(
        child: SelectionFloatingCapsule(
          selectedText: selection.currentSelectedText(layout),
          isBoxSelectMode: selection.isBoxSelectMode,
          isRecognizing: selection.isEvaluatingBox,
          onTranslate: () => onPassageSelected(
            selection.currentSelectedText(layout),
            openGuideTab: false,
          ),
          onExplain: () => onPassageSelected(
            selection.currentSelectedText(layout),
            openGuideTab: true,
          ),
          onEnterBoxSelect: selection.isBoxSelectMode ? null : onEnterBoxSelect,
          onDismiss: onDismiss,
        ),
      ),
    );
  }
}

/// Subtle floating corner page indicator (`1 / 5`) for continuous PDF stream (`V2.7.0` & `P3`).
class PdfCornerPageIndicator extends StatelessWidget {
  const PdfCornerPageIndicator({
    required this.currentPage,
    required this.totalPages,
    required this.palette,
    this.toolbarVisible = false,
    super.key,
  });

  final int currentPage;
  final int totalPages;
  final LingferPalette palette;
  final bool toolbarVisible;

  @override
  Widget build(BuildContext context) {
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    return Positioned(
      right: 14,
      bottom: safeBottom + 14,
      child: IgnorePointer(
        child: AnimatedOpacity(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : LingferTokens.animationDuration,
          curve: LingferTokens.animationCurve,
          opacity: toolbarVisible ? 0.0 : 1.0,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: palette.surface.withValues(alpha: 0.88),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: palette.divider),
            ),
            child: Text(
              '${currentPage + 1} / $totalPages',
              style: TextStyle(
                color: palette.inkSecondary,
                fontSize: LingferTokens.fontSizeGloss,
                fontWeight: FontWeight.w600,
                fontFeatures: const <FontFeature>[
                  FontFeature.tabularFigures(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Virtualized single-page slot inside the document-wide continuous zoom `ListView` (`V2.7.0`).
class PdfZoomedPageSlot extends StatelessWidget {
  const PdfZoomedPageSlot({
    required this.viewportWidth,
    required this.scaledWidth,
    required this.scaledHeight,
    required this.effectivePanX,
    required this.bottomGap,
    required this.child,
    super.key,
  });

  final double viewportWidth;
  final double scaledWidth;
  final double scaledHeight;
  final double effectivePanX;
  final double bottomGap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: bottomGap),
      child: SizedBox(
        width: viewportWidth,
        height: scaledHeight,
        child: ClipRect(
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: scaledWidth,
            maxWidth: scaledWidth,
            minHeight: scaledHeight,
            maxHeight: scaledHeight,
            child: Transform.translate(
              offset: Offset(effectivePanX, 0),
              child: SizedBox(
                width: scaledWidth,
                height: scaledHeight,
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
