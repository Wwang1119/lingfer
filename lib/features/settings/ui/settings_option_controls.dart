import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/editorial_segmented_bar.dart';
import '../../../shared/widgets/selectable_action.dart';

/// Crisp editorial grouped container with refined `1px` border and low visual
/// weight across Light, Sepia, and Dark themes (`R3`).
class SettingsSectionSurface extends StatelessWidget {
  const SettingsSectionSurface({
    required this.child,
    this.padding = const EdgeInsets.all(LingferTokens.space16),
    this.onTap,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(LingferTokens.cardRadius),
        border: Border.all(color: palette.divider),
      ),
      child: child,
    );
    if (onTap == null) return box;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: box,
    );
  }
}

/// Adaptive option bar (`R3`) uses the shared segmented control when all
/// labels fit comfortably on a single row, and automatically wraps into clean
/// multi-line choice chips (`大字时分行`) under narrow width or large `TextScaler`.
class SettingsAdaptiveOptionBar<T extends Object> extends StatelessWidget {
  const SettingsAdaptiveOptionBar({
    required this.value,
    required this.options,
    required this.onChanged,
    super.key,
  });

  final T value;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;

  bool _fitsSingleSegmentedRow(BuildContext context, double maxWidth) {
    if (!maxWidth.isFinite || maxWidth <= 0 || options.isEmpty) return false;
    final scaler = MediaQuery.textScalerOf(context);
    final colWidth = (maxWidth - 8.0) / options.length;
    const style = TextStyle(
      fontSize: LingferTokens.fontSizeCaption + 1,
      fontWeight: FontWeight.w600,
    );
    for (final (_, label) in options) {
      final tp = TextPainter(
        locale: Localizations.maybeLocaleOf(context),
        text: TextSpan(text: label, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final fits =
          tp.width + 18.0 <= colWidth &&
          colWidth >= LingferTokens.minTouchTarget;
      tp.dispose();
      if (!fits) {
        return false;
      }
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (_fitsSingleSegmentedRow(context, constraints.maxWidth)) {
          return LingferEditorialSegmentedBar<T>(
            value: value,
            items: <EditorialSegmentItem<T>>[
              for (final (optVal, label) in options)
                EditorialSegmentItem<T>(value: optVal, label: label),
            ],
            onChanged: onChanged,
          );
        }
        return Wrap(
          spacing: LingferTokens.space8,
          runSpacing: LingferTokens.space8,
          children: <Widget>[
            for (final (optVal, label) in options)
              _WrappedOptionChip(
                label: label,
                selected: optVal == value,
                palette: palette,
                onTap: () {
                  if (optVal == value) return;
                  HapticFeedback.selectionClick();
                  onChanged(optVal);
                },
              ),
          ],
        );
      },
    );
  }
}

class _WrappedOptionChip extends StatelessWidget {
  const _WrappedOptionChip({
    required this.label,
    required this.selected,
    required this.palette,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final LingferPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SelectableAction(
      label: label,
      selected: selected,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: LingferTokens.minTouchTarget,
          minWidth: LingferTokens.minTouchTarget,
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: LingferTokens.space12,
            vertical: LingferTokens.space8,
          ),
          decoration: BoxDecoration(
            color: selected ? palette.brand : palette.background,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? palette.brand : palette.divider,
            ),
          ),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: selected ? palette.onBrand : palette.ink,
                fontSize: LingferTokens.fontSizeCaption + 1,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
