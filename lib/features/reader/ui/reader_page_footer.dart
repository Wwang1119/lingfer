import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show IconButton;

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';

/// Fixed navigation area outside the text selection region. Chapter names
/// remain available to screen readers even when a long title is elided.
class ReaderPageFooter extends StatelessWidget {
  const ReaderPageFooter({
    required this.label,
    required this.end,
    required this.previous,
    required this.next,
    super.key,
  });

  final String label;
  final bool end;
  final VoidCallback? previous, next;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return SizedBox(
      height: LingferTokens.minTouchTarget,
      child: SelectionContainer.disabled(
        child: Row(
          children: [
            IconButton(
              tooltip: LingferReaderStrings.previousPage,
              onPressed: previous,
              icon: const Icon(
                CupertinoIcons.chevron_left,
                size: LingferTokens.fontSizeBody,
              ),
            ),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: end ? palette.brand : palette.inkSecondary,
                  fontSize: LingferTokens.fontSizeCaption,
                ),
              ),
            ),
            IconButton(
              tooltip: LingferReaderStrings.nextPage,
              onPressed: next,
              icon: const Icon(
                CupertinoIcons.chevron_right,
                size: LingferTokens.fontSizeBody,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
