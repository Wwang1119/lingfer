import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';

/// Platform-native confirmation / notice dialog (`P4 · 逐项补齐差异`):
/// renders `CupertinoAlertDialog` on iOS/macOS and Material 3 `AlertDialog` on Android.
Future<bool?> showLingferPlatformAlertDialog({
  required BuildContext context,
  required String title,
  required String message,
  required String confirmLabel,
  String? cancelLabel,
  bool isDestructive = false,
}) {
  final platform = Theme.of(context).platform;
  final isApple =
      platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;

  if (isApple) {
    return showCupertinoDialog<bool>(
      context: context,
      builder: (dlgCtx) => CupertinoAlertDialog(
        title: Text(title),
        content: Text(message),
        actions: <CupertinoDialogAction>[
          if (cancelLabel != null)
            CupertinoDialogAction(
              onPressed: () => Navigator.of(dlgCtx).pop(false),
              child: Text(cancelLabel),
            ),
          CupertinoDialogAction(
            isDefaultAction: !isDestructive,
            isDestructiveAction: isDestructive,
            onPressed: () => Navigator.of(dlgCtx).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
  }

  final palette = LingferAppTheme.paletteOf(context);
  return showDialog<bool>(
    context: context,
    builder: (dlgCtx) => AlertDialog(
      scrollable: true,
      backgroundColor: palette.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LingferTokens.cardRadius),
        side: BorderSide(color: palette.divider),
      ),
      title: Text(
        title,
        style: TextStyle(
          color: palette.ink,
          fontSize: LingferTokens.fontSizeCardTitle + 1,
          fontWeight: FontWeight.w600,
        ),
      ),
      content: Text(
        message,
        style: TextStyle(
          color: palette.inkSecondary,
          fontSize: LingferTokens.fontSizeBody - 2,
          height: 1.45,
        ),
      ),
      actions: <Widget>[
        if (cancelLabel != null)
          TextButton(
            onPressed: () => Navigator.of(dlgCtx).pop(false),
            child: Text(
              cancelLabel,
              style: TextStyle(color: palette.inkSecondary),
            ),
          ),
        TextButton(
          onPressed: () => Navigator.of(dlgCtx).pop(true),
          child: Text(
            confirmLabel,
            style: TextStyle(
              color: isDestructive ? palette.danger : palette.brand,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}
