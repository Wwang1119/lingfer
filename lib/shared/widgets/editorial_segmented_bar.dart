import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import 'selectable_action.dart';

/// Descriptor for a single segment in [LingferEditorialSegmentedBar].
@immutable
class EditorialSegmentItem<T extends Object> {
  const EditorialSegmentItem({
    required this.value,
    required this.label,
    this.countBadge,
  });

  final T value;
  final String label;
  final int? countBadge;
}

/// Paper-harmonized sliding segmented control replacing stock grey
/// `CupertinoSlidingSegmentedControl` across Bookshelf, Vocab, and Settings.
///
/// Features a warm recessed paper track, zero harsh pipe dividers, a continuous
/// gliding elevated thumb, horizontal thumb-scrubbing, and Taptic feedback.
class LingferEditorialSegmentedBar<T extends Object> extends StatefulWidget {
  const LingferEditorialSegmentedBar({
    required this.value,
    required this.items,
    required this.onChanged,
    this.height = 38,
    super.key,
  });

  final T value;
  final List<EditorialSegmentItem<T>> items;
  final ValueChanged<T> onChanged;
  final double height;

  @override
  State<LingferEditorialSegmentedBar<T>> createState() =>
      _EditorialSegmentedBarState<T>();
}

class _EditorialSegmentedBarState<T extends Object>
    extends State<LingferEditorialSegmentedBar<T>> {
  List<EditorialSegmentItem<T>> get items => widget.items;
  T get value => widget.value;
  int? _dragIndex;
  bool _cancelled = false;

  // A drag previews the selection. Committing it just once on release avoids
  // popping more than one route when a picker dismisses itself on selection.
  void _preview(Offset position, double inset, double slotWidth) {
    if (_cancelled || items.isEmpty || slotWidth <= 0) return;
    final slot = ((position.dx - inset) ~/ slotWidth).clamp(
      0,
      items.length - 1,
    );
    final index = Directionality.of(context) == TextDirection.rtl
        ? items.length - 1 - slot
        : slot;
    if (_dragIndex != index) setState(() => _dragIndex = index);
  }

  void _finishPreview({required bool commit}) {
    final index = _dragIndex;
    if (index == null) return;
    setState(() => _dragIndex = null);
    if (commit && !_cancelled) _selectIndex(index);
  }

  int get _selectedIndex {
    for (var i = 0; i < items.length; i++) {
      if (items[i].value == value) return i;
    }
    return 0;
  }

  void _selectIndex(int index) {
    if (index < 0 || index >= items.length) return;
    final next = items[index].value;
    if (next == value) return;
    HapticFeedback.selectionClick();
    widget.onChanged(next);
  }

  Widget _buildSlidingThumb({
    required LingferPalette palette,
    required bool isDark,
    required bool reduceMotion,
    required double thumbLeft,
    required double slotW,
    required double inset,
  }) {
    return AnimatedPositioned(
      duration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      left: thumbLeft,
      top: inset,
      bottom: inset,
      width: slotW,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: LingferTokens.segmentedThumbColor(palette),
          borderRadius: BorderRadius.circular(9.5),
          border: Border.all(
            color: isDark
                ? LingferTokens.darkSubtleBorder
                : LingferTokens.lightSubtleBorder,
            width: 0.7,
          ),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: isDark ? const Color(0x40000000) : const Color(0x12162841),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
      ),
    );
  }

  Widget _choices(LingferPalette palette, int active) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, item) in items.indexed)
          Expanded(
            child: SelectableAction(
              label: [
                item.label,
                if (item.countBadge != null) '${item.countBadge}',
              ].join('，'),
              selected: item.value == widget.value,
              onTap: () => _selectIndex(i),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: _SegmentLabelContent(
                    item: item,
                    selected: i == active,
                    palette: palette,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  @override
  void didUpdateWidget(LingferEditorialSegmentedBar<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_dragIndex == null) return;
    if (value != oldWidget.value ||
        items.length != oldWidget.items.length ||
        items.indexed.any((e) => e.$2.value != oldWidget.items[e.$1].value)) {
      _dragIndex = null;
      _cancelled = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final palette = LingferAppTheme.paletteOf(context);
    final isDark = palette.brightness == Brightness.dark;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final activeIdx = _dragIndex?.clamp(0, items.length - 1) ?? _selectedIndex;

    final thumb = Directionality.of(context) == TextDirection.rtl
        ? items.length - 1 - activeIdx
        : activeIdx;
    return LayoutBuilder(
      builder: (context, constraints) {
        const inset = 3.0;
        final labelSize = MediaQuery.textScalerOf(
          context,
        ).scale(LingferTokens.fontSizeCaption + .5);
        final minHeight = (labelSize * 1.35 + 14).clamp(
          LingferTokens.minTouchTarget +
              2, // Inner gesture target clears the track border.
          double.infinity,
        );
        final totalW = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 280.0;
        final slotW =
            (totalW - inset * 2).clamp(24.0, double.infinity) / items.length;

        // The framework may report drag end after a pointer cancellation.
        return Listener(
          onPointerCancel: (_) => _finishPreview(commit: false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onHorizontalDragStart: (d) {
              _cancelled = false;
              _preview(d.localPosition, inset, slotW);
            },
            onHorizontalDragUpdate: (d) =>
                _preview(d.localPosition, inset, slotW),
            onHorizontalDragEnd: (_) => _finishPreview(commit: true),
            onHorizontalDragCancel: () => _finishPreview(commit: false),
            child: Container(
              height: widget.height > minHeight ? widget.height : minHeight,
              decoration: BoxDecoration(
                color: LingferTokens.segmentedTrackColor(palette),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDark
                      ? LingferTokens.darkSubtleBorder
                      : palette.divider.withValues(alpha: 0.75),
                  width: 0.8,
                ),
              ),
              child: Stack(
                children: <Widget>[
                  _buildSlidingThumb(
                    palette: palette,
                    isDark: isDark,
                    reduceMotion: reduceMotion,
                    thumbLeft: inset + thumb * slotW,
                    slotW: slotW,
                    inset: inset,
                  ),
                  _choices(palette, activeIdx),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SegmentLabelContent<T extends Object> extends StatelessWidget {
  const _SegmentLabelContent({
    required this.item,
    required this.selected,
    required this.palette,
  });

  final EditorialSegmentItem<T> item;
  final bool selected;
  final LingferPalette palette;

  @override
  Widget build(BuildContext context) {
    final textColor = selected ? palette.ink : palette.inkSecondary;
    final badge = item.countBadge;

    if (badge == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Text(
          item.label,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: textColor,
            fontSize: LingferTokens.fontSizeCaption + 0.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            letterSpacing: 0.1,
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
          ),
        ),
      );
    }

    final isDark = palette.brightness == Brightness.dark;
    final badgeBg = selected
        ? (isDark ? LingferTokens.brandPillDark : LingferTokens.brandTintLight)
        : palette.divider.withValues(alpha: 0.55);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Flexible(
            child: Text(
              item.label,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: textColor,
                fontSize: LingferTokens.fontSizeCaption + 0.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 5),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
            decoration: BoxDecoration(
              color: badgeBg,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '$badge',
              style: TextStyle(
                color: selected ? palette.brand : palette.inkSecondary,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
