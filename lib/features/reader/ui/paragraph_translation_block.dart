import 'package:flutter/cupertino.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../settings/data/reading_prefs.dart';

/// Inline collapsible paragraph translation block with non-modal retry (`T3.6` & `R1`).
class ParagraphTranslationBlock extends StatelessWidget {
  const ParagraphTranslationBlock({
    required this.isLoading,
    required this.onCollapse,
    required this.onRetry,
    this.translationText,
    this.requiresConsent = false,
    this.errorText,
    this.typography,
    super.key,
  });

  final bool isLoading;
  final String? translationText;
  final String? errorText;
  final VoidCallback onCollapse;
  final VoidCallback? onRetry;
  final bool requiresConsent;
  final ReaderTypographyScale? typography;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final scale =
        typography ??
        ReaderTypographyScale.fromFontSize(LingferTokens.defaultReaderFontSize);

    return Container(
      margin: const EdgeInsets.only(top: LingferTokens.space8),
      padding: const EdgeInsets.all(LingferTokens.space12),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(LingferTokens.cardRadius),
        border: Border.all(color: palette.divider),
      ),
      child: isLoading
          ? const Align(
              alignment: Alignment.centerLeft,
              child: CupertinoActivityIndicator(),
            )
          : errorText != null
          ? Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    errorText!,
                    style: TextStyle(
                      color: palette.inkSecondary,
                      fontSize: scale.secondarySenseFontSize,
                    ),
                  ),
                ),
                if (onRetry != null)
                  CupertinoButton(
                    padding: const EdgeInsets.symmetric(
                      horizontal: LingferTokens.space8,
                    ),
                    onPressed: onRetry,
                    child: Text(
                      requiresConsent ? '联网说明' : LingferStrings.retry,
                    ),
                  ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  translationText ?? '',
                  style: TextStyle(
                    color: LingferTokens.readerTranslationInk(palette),
                    fontSize: scale.translationFontSize,
                    height: 1.54,
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: CupertinoButton(
                    padding: EdgeInsets.zero,
                    onPressed: onCollapse,
                    child: Text(
                      LingferStrings.collapseTranslation,
                      style: TextStyle(
                        color: palette.brand,
                        fontSize: LingferTokens.fontSizeCaption,
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
