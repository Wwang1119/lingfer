import 'package:flutter/material.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';

/// Rounded bottom sheet container using [LingferTokens.sheetRadius].
class LingferBottomSheetShell extends StatelessWidget {
  const LingferBottomSheetShell({
    required this.child,
    this.title,
    this.trailing,
    this.maxHeightFactor = 0.62,
    super.key,
  });

  final String? title;
  final Widget? trailing;
  final Widget child;
  final double maxHeightFactor;

  static Future<T?> show<T>({
    required BuildContext context,
    required WidgetBuilder builder,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: LingferTokens.scrim,
      builder: builder,
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final maxHeight = MediaQuery.sizeOf(context).height * maxHeightFactor;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Container(
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(LingferTokens.sheetRadius),
          ),
          border: Border(top: BorderSide(color: palette.divider)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              LingferTokens.space24,
              LingferTokens.space12,
              LingferTokens.space24,
              LingferTokens.space24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Center(
                  child: Container(
                    width: LingferTokens.space32,
                    height: LingferTokens.space4,
                    decoration: BoxDecoration(
                      color: palette.divider,
                      borderRadius: BorderRadius.circular(LingferTokens.space4),
                    ),
                  ),
                ),
                if (title != null || trailing != null) ...<Widget>[
                  const SizedBox(height: LingferTokens.space16),
                  Row(
                    children: <Widget>[
                      if (title != null)
                        Expanded(
                          child: Text(
                            title!,
                            style: TextStyle(
                              color: palette.ink,
                              fontSize: LingferTokens.fontSizeCardTitle,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ?trailing,
                    ],
                  ),
                ],
                const SizedBox(height: LingferTokens.space16),
                Flexible(child: child),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
