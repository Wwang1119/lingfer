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

/// Unscaled floating selection capsule positioned via `_zoomCtrl` matrix (`P1-1`).
class PdfUnscaledCapsuleLayer extends StatelessWidget {
  const PdfUnscaledCapsuleLayer({
    required this.zoomCtrl,
    required this.pageSize,
    required this.layout,
    required this.selection,
    required this.canStitchNext,
    required this.onPassageSelected,
    required this.onEnterBoxSelect,
    required this.onStitchNextPage,
    required this.onUndoAutoStitch,
    required this.onDismiss,
    super.key,
  });

  final TransformationController zoomCtrl;
  final Size pageSize;
  final PdfPageLayoutData? layout;
  final PdfPageSelectionState selection;
  final bool canStitchNext;
  final void Function(String selectedText, {required bool openGuideTab})
      onPassageSelected;
  final VoidCallback onEnterBoxSelect;
  final VoidCallback onStitchNextPage;
  final VoidCallback onUndoAutoStitch;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Matrix4>(
      valueListenable: zoomCtrl,
      builder: (_, matrix, _) => Positioned(
        left: 8,
        right: 8,
        top: PdfCropOcrHelper.computeZoomedCapsuleTopOffset(
          pageSize: pageSize,
          zoomScale: matrix.getMaxScaleOnAxis(),
          zoomTranslateY: matrix.getTranslation().y,
          layout: layout,
          rangeStart: selection.rangeStart,
          marqueeNorm: selection.marqueeNorm,
        ),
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
            onStitchNextPage: canStitchNext ? onStitchNextPage : null,
            isStitchingNextPage: selection.isStitchingNext,
            autoStitchedNotice: selection.autoStitchedNoticeText,
            onUndoAutoStitch: onUndoAutoStitch,
            onDismiss: onDismiss,
          ),
        ),
      ),
    );
  }
}
