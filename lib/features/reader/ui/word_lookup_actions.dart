import 'package:flutter/cupertino.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';

class LookupCollapsibleToggleRow extends StatelessWidget {
  const LookupCollapsibleToggleRow({
    required this.label,
    required this.expanded,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: LingferTokens.space4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Text(
              label,
              style: TextStyle(
                color: palette.inkSecondary,
                fontSize: LingferTokens.fontSizeCaption,
                fontWeight: FontWeight.w600,
              ),
            ),
            Icon(
              expanded ? CupertinoIcons.chevron_up : CupertinoIcons.chevron_down,
              size: 14,
              color: palette.inkSecondary,
            ),
          ],
        ),
      ),
    );
  }
}

class LookupActionButtons extends StatelessWidget {
  const LookupActionButtons({
    required this.dictFirst,
    required this.isAlreadySaved,
    required this.onSaveVocab,
    required this.onMarkKnown,
    this.onTranslateParagraph,
    super.key,
  });

  final bool dictFirst;
  final bool isAlreadySaved;
  final VoidCallback onSaveVocab;
  final VoidCallback onMarkKnown;
  final VoidCallback? onTranslateParagraph;

  @override
  Widget build(BuildContext context) {
    final showTranslatePrimary = !dictFirst && onTranslateParagraph != null;

    if (showTranslatePrimary) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          LingferPrimaryButton(
            label: LingferStrings.translateWholeParagraph,
            icon: CupertinoIcons.text_bubble_fill,
            onPressed: () {
              Navigator.of(context).pop();
              onTranslateParagraph!();
            },
          ),
          const SizedBox(height: LingferTokens.space12),
          Row(
            children: <Widget>[
              Expanded(
                child: LingferSecondaryButton(
                  label: isAlreadySaved
                      ? LingferStrings.alreadyInVocab
                      : LingferStrings.addToVocab,
                  icon: isAlreadySaved
                      ? CupertinoIcons.checkmark_alt
                      : CupertinoIcons.bookmark,
                  onPressed: isAlreadySaved ? null : onSaveVocab,
                ),
              ),
              const SizedBox(width: LingferTokens.space12),
              Expanded(
                child: LingferSecondaryButton(
                  label: LingferStrings.markAsKnown,
                  onPressed: onMarkKnown,
                ),
              ),
            ],
          ),
        ],
      );
    }

    return Row(
      children: <Widget>[
        Expanded(
          flex: 3,
          child: LingferPrimaryButton(
            label: isAlreadySaved
                ? LingferStrings.alreadyInVocab
                : LingferStrings.addToVocab,
            icon: isAlreadySaved
                ? CupertinoIcons.checkmark_alt
                : CupertinoIcons.bookmark_fill,
            onPressed: isAlreadySaved ? null : onSaveVocab,
          ),
        ),
        const SizedBox(width: LingferTokens.space12),
        Expanded(
          flex: 2,
          child: LingferSecondaryButton(
            label: LingferStrings.markAsKnown,
            onPressed: onMarkKnown,
          ),
        ),
      ],
    );
  }
}
