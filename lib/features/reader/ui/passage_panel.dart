import 'package:flutter/cupertino.dart';

import '../../../app/strings.dart';
import '../../../app/theme/tokens.dart';
import 'passage_comprehension_cards.dart';

/// Keep the controls visible when space permits. On a short phone or with
/// very large fonts the header scrolls with the text, including at min extent.
class PassagePanel extends StatelessWidget {
  const PassagePanel({
    required this.palette,
    required this.isGuide,
    required this.isAcademic,
    required this.changeTab,
    required this.changeStyle,
    required this.onScrollReady,
    required this.child,
    this.onStop,
    super.key,
  });

  final LingferPalette palette;
  final bool isGuide, isAcademic;
  final ValueChanged<bool> changeTab;
  final VoidCallback changeStyle;
  final ValueChanged<ScrollController> onScrollReady;
  final VoidCallback? onStop;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final short = MediaQuery.sizeOf(context).height < 500;
    return DraggableScrollableSheet(
      initialChildSize: short || scale > 1.5 ? .82 : .56,
      minChildSize: .36,
      maxChildSize: .88,
      expand: false,
      builder: (ctx, controller) {
        onScrollReady(controller);
        return Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: LingferTokens.sheetMaxWidth,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(LingferTokens.sheetRadius),
                ),
              ),
              child: SafeArea(
                top: false,
                child: LayoutBuilder(
                  builder: (_, box) => _contents(
                    controller,
                    pin:
                        box.maxHeight >= (onStop == null ? 215 : 272) &&
                        scale <= 2,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _contents(ScrollController controller, {required bool pin}) {
    final header = ComprehensionSheetHeader(
      isGuideTab: isGuide,
      isAcademicStyle: isAcademic,
      palette: palette,
      onTabChanged: changeTab,
      onSwitchStyleLink: changeStyle,
    );
    final activity = _PassageActivity(
      label: isGuide
          ? LingferPassageStrings.explaining
          : LingferPassageStrings.translating,
      palette: palette,
      onStop: onStop,
    );
    return Column(
      children: [
        if (pin) ...[header, activity],
        Expanded(
          child: ListView(
            controller: controller,
            padding: EdgeInsets.zero,
            children: [
              if (!pin) ...[header, activity],
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  LingferTokens.space24,
                  LingferTokens.space8,
                  LingferTokens.space24,
                  LingferTokens.space24,
                ),
                child: child,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PassageActivity extends StatelessWidget {
  const _PassageActivity({
    required this.label,
    required this.palette,
    required this.onStop,
  });

  final String label;
  final LingferPalette palette;
  final VoidCallback? onStop;

  @override
  Widget build(BuildContext context) {
    if (onStop == null) return const SizedBox.shrink();
    final style = TextStyle(
      color: palette.inkSecondary,
      fontSize: LingferTokens.fontSizeCaption + 1,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: LingferTokens.space24),
      child: Row(
        children: [
          Icon(CupertinoIcons.ellipsis_circle, size: 18, color: palette.brand),
          const SizedBox(width: LingferTokens.space8),
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(label, style: style),
            ),
          ),
          const SizedBox(width: LingferTokens.space8),
          CupertinoButton(
            minimumSize: const Size.square(48),
            padding: EdgeInsets.zero,
            onPressed: onStop,
            child: Text(
              LingferPassageStrings.stop,
              style: style.copyWith(color: palette.brand),
            ),
          ),
        ],
      ),
    );
  }
}
