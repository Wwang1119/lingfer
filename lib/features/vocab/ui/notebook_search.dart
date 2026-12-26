import 'package:flutter/cupertino.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';

class NotebookSearch extends StatelessWidget {
  const NotebookSearch({
    required this.controller,
    required this.hint,
    required this.onChanged,
    required this.onCancel,
    this.autofocus = false,
    this.fieldKey,
    super.key,
  });
  final TextEditingController controller;
  final String hint;
  final Key? fieldKey;
  final ValueChanged<String> onChanged;
  final VoidCallback onCancel;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final p = LingferAppTheme.paletteOf(context);
    return Row(
      children: [
        Expanded(
          child: CupertinoSearchTextField(
            key: fieldKey,
            autofocus: autofocus,
            controller: controller,
            placeholder: hint,
            backgroundColor: p.surface,
            itemColor: p.inkSecondary,
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
            style: TextStyle(
              color: p.ink,
              fontSize: 16,
              fontFamily: LingferTokens.glossFontFamily,
              fontFamilyFallback: LingferTokens.mixedTextFallback,
            ),
            placeholderStyle: TextStyle(
              color: p.inkSecondary,
              fontSize: 16,
              fontFamily: LingferTokens.glossFontFamily,
              fontFamilyFallback: LingferTokens.mixedTextFallback,
            ),
            onChanged: onChanged,
            onSuffixTap: () {
              controller.clear();
              onChanged('');
            },
            onSubmitted: (_) => FocusScope.of(context).unfocus(),
          ),
        ),
        CupertinoButton(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.all(8),
          onPressed: onCancel,
          child: Text(
            LingferStrings.cancel,
            style: TextStyle(
              color: p.brand,
              fontSize: LingferTokens.fontSizeCaption,
            ),
          ),
        ),
      ],
    );
  }
}
