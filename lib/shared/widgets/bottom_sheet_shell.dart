import 'dart:math' as math;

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
    bool useRootNavigator = true,
    Color? barrierColor,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      useRootNavigator: useRootNavigator,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: barrierColor ?? LingferTokens.scrim,
      builder: builder,
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final mqSize = MediaQuery.sizeOf(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final topPadding = MediaQuery.paddingOf(context).top;
    final isDark = palette.brightness == Brightness.dark;

    return LayoutBuilder(
      builder: (context, constraints) {
        final effW = mqSize.width > 0
            ? mqSize.width
            : (constraints.hasBoundedWidth ? constraints.maxWidth : 393.0);
        final effH = mqSize.height > 0
            ? mqSize.height
            : (constraints.hasBoundedHeight ? constraints.maxHeight : 852.0);
        final availableAboveKeyboard = math.max(
          180.0,
          effH - bottomInset - topPadding - LingferTokens.space12,
        );
        final maxHeight = math.min(
          effH * maxHeightFactor,
          availableAboveKeyboard,
        );
        final isWide = effW >= 560;

        return AnimatedPadding(
          duration: const Duration(milliseconds: 180),
          curve: LingferTokens.animationCurve,
          padding: EdgeInsets.only(bottom: bottomInset),
          child: Align(
            alignment: Alignment.bottomCenter,
            heightFactor: 1.0,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: maxHeight,
                maxWidth: isWide ? LingferTokens.sheetMaxWidth : double.infinity,
              ),
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
                child: Container(
                  margin: isWide
                      ? const EdgeInsets.only(bottom: LingferTokens.space16)
                      : EdgeInsets.zero,
                  decoration: BoxDecoration(
                    color: palette.background,
                    borderRadius: isWide
                        ? BorderRadius.circular(LingferTokens.sheetRadius)
                        : const BorderRadius.vertical(
                            top: Radius.circular(LingferTokens.sheetRadius),
                          ),
                    border: Border.all(
                      color: isDark
                          ? LingferTokens.darkSubtleBorder
                          : LingferTokens.lightSubtleBorder,
                    ),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: isDark
                            ? LingferTokens.navShadowDark
                            : LingferTokens.navShadowLight,
                        blurRadius: 36,
                        offset: const Offset(0, -8),
                      ),
                    ],
                  ),
                  child: SafeArea(
                    top: false,
                    bottom: bottomInset == 0,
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
                              width: 38,
                              height: 4.5,
                              decoration: BoxDecoration(
                                color: LingferTokens.grabberColor,
                                borderRadius:
                                    BorderRadius.circular(LingferTokens.space4),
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
                                        fontSize:
                                            LingferTokens.fontSizePageTitle - 3,
                                        fontWeight: FontWeight.w700,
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
              ),
            ),
          ),
        );
      },
    );
  }
}
