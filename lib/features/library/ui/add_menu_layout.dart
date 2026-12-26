import 'dart:math' as math;
import 'package:flutter/widgets.dart';

Rect? addMenuAnchor(GlobalKey key) {
  final context = key.currentContext;
  if (context == null || !context.mounted) return null;
  final box = context.findRenderObject();
  if (box is! RenderBox || !box.attached || !box.hasSize) return null;
  final rect = box.localToGlobal(Offset.zero) & box.size;
  return rect.isFinite ? rect : null;
}

/// The dialog chooses its pane before the menu is laid out. Read its origin
/// from the same media geometry, never from a transition that has no size yet.
Offset addMenuPaneOrigin(MediaQueryData screen, Offset? target) {
  if (target == null || screen.displayFeatures.isEmpty) return Offset.zero;
  final panels = DisplayFeatureSubScreen.subScreensInBounds(
    Offset.zero & screen.size,
    DisplayFeatureSubScreen.avoidBounds(screen),
  );
  var best = Offset.zero;
  var distance = double.infinity;
  for (final panel in panels) {
    final nearest = Offset(
      target.dx.clamp(panel.left, panel.right),
      target.dy.clamp(panel.top, panel.bottom),
    );
    final diff = (target - nearest).distanceSquared;
    if (diff < distance) {
      distance = diff;
      best = panel.topLeft;
    }
  }
  return best;
}

/// Both fold sub-screens and split views can be much narrower than the
/// window. The menu fits the available pane even when its last row wraps.
class AddMenuLayout extends SingleChildLayoutDelegate {
  AddMenuLayout(this.anchor, this.insets);

  final Rect? anchor;
  final EdgeInsets insets;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final available = math.max(0.0, constraints.maxWidth - insets.horizontal);
    final w = math.min(244.0, available - math.min(32.0, available * .1));
    return BoxConstraints(
      minWidth: w,
      maxWidth: w,
      maxHeight: math.max(0, constraints.maxHeight - insets.vertical - 16),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final spare = math.max(
      0.0,
      size.width - insets.horizontal - childSize.width,
    );
    final gap = math.min(16.0, spare / 2);
    final left = insets.left + gap;
    final right = insets.left + spare - gap;
    final top = insets.top + 8;
    final bottom = math.max(
      top,
      size.height - insets.bottom - 8 - childSize.height,
    );
    final desiredLeft = anchor == null
        ? right
        : anchor!.right - childSize.width;
    final desiredTop = (anchor?.bottom ?? (top + 44)) + 8;
    return Offset(
      desiredLeft.clamp(left, math.max(left, right)),
      desiredTop.clamp(top, bottom),
    );
  }

  @override
  bool shouldRelayout(AddMenuLayout old) =>
      old.anchor != anchor || old.insets != insets;
}
