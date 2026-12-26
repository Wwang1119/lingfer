import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';

/// A single accessible and keyboard-focusable choice. Its decorative icon and
/// badge are excluded so that the exact count is announced only once.
class SelectableAction extends StatefulWidget {
  const SelectableAction({
    required this.label,
    required this.selected,
    this.radio = false,
    required this.onTap,
    required this.child,
    super.key,
  }) : explicitChildren = false;

  const SelectableAction.button({
    required this.label,
    required this.onTap,
    required this.child,
    this.explicitChildren = false,
    super.key,
  }) : selected = null,
       radio = false;
  final String label;
  final bool? selected;
  final bool radio;
  final bool explicitChildren;
  final VoidCallback onTap;
  final Widget child;
  @override
  State<SelectableAction> createState() => _SelectableActionState();
}

class _SelectableActionState extends State<SelectableAction> {
  bool _focused = false;
  KeyEventResult _activate(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    if (key != LogicalKeyboardKey.enter &&
        key != LogicalKeyboardKey.numpadEnter &&
        key != LogicalKeyboardKey.space) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent) widget.onTap();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return Semantics(
      button: widget.radio ? null : true,
      checked: widget.radio ? widget.selected : null,
      container: true,
      selected: widget.radio ? null : widget.selected,
      excludeSemantics: !widget.explicitChildren,
      explicitChildNodes: widget.explicitChildren,
      focusable: true,
      focused: _focused,
      inMutuallyExclusiveGroup: widget.selected != null,
      onTap: widget.onTap,
      label: widget.label,
      child: Focus(
        includeSemantics: false,
        onKeyEvent: _activate,
        onFocusChange: (hasFocus) {
          if (mounted) setState(() => _focused = hasFocus);
        },
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            excludeFromSemantics: true,
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(LingferTokens.space12),
                border: _focused
                    ? Border.all(color: palette.brand, width: 2)
                    : null,
              ),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}
