import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../domain/reading_mode.dart';

/// Compact paper-harmonized segmented switch in the reader top bar toggling
/// PDF Original vs Reflow (`Phase F` + `P3`).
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
      child: SizedBox(
        width: 112,
        child: LingferEditorialSegmentedBar<bool>(
          height: 44,
          value: isOriginalLayout,
          items: const <EditorialSegmentItem<bool>>[
            EditorialSegmentItem<bool>(
              value: true,
              label: LingferStrings.pdfModeOriginal,
            ),
            EditorialSegmentItem<bool>(
              value: false,
              label: LingferStrings.pdfModeReflow,
            ),
          ],
          onChanged: onChanged,
        ),
      ),
    );
  }
}

/// Top-bar capsule showing active [ReadingMode] (`学习 / 阅读 / 对照`), opening
/// a three-option picker sheet on tap (`Stage G1` + `P3`).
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
      child: Semantics(
        button: true,
        label: '选择阅读模式',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            HapticFeedback.selectionClick();
            _showModeSheet(context);
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Center(
              widthFactor: 1,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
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
          maxHeightFactor: 0.82,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                LingferEditorialSegmentedBar<ReadingMode>(
                  value: _effectiveMode,
                  items: <EditorialSegmentItem<ReadingMode>>[
                    for (final m in modes)
                      EditorialSegmentItem<ReadingMode>(
                        value: m,
                        label: m.labelZh,
                      ),
                  ],
                  onChanged: (next) {
                    Navigator.of(sheetCtx).pop();
                    onSelected(next);
                  },
                ),
                const SizedBox(height: LingferTokens.space16),
                for (final m in modes)
                  Padding(
                    padding: const EdgeInsets.only(
                      bottom: LingferTokens.space8,
                    ),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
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
                          borderRadius: BorderRadius.circular(
                            LingferTokens.space8,
                          ),
                          border: Border.all(
                            color: m == _effectiveMode
                                ? p.brand.withValues(alpha: 0.35)
                                : p.divider,
                          ),
                        ),
                        child: Text(
                          '${m.labelZh}：${LingferStrings.readingModeHint(m.storageKey)}',
                          style: TextStyle(
                            color: m == _effectiveMode
                                ? p.brand
                                : p.inkSecondary,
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
          ),
        );
      },
    );
  }
}
