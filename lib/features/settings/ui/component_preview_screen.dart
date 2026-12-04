import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';

/// Debug-only component gallery showcasing all 6 foundational components
/// across Light, Sepia, and Dark themes (`T1.3`).
class ComponentPreviewScreen extends ConsumerWidget {
  const ComponentPreviewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = LingferAppTheme.paletteOf(context);
    final currentKind = ref.watch(themeKindProvider);

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.surface,
        foregroundColor: palette.ink,
        elevation: 0,
        title: const Text(LingferStrings.debugComponentGallery),
      ),
      body: ListView(
        padding: const EdgeInsets.all(LingferTokens.space24),
        children: <Widget>[
          CupertinoSlidingSegmentedControl<LingferThemeKind>(
            groupValue: currentKind,
            children: const <LingferThemeKind, Widget>{
              LingferThemeKind.light: Text(LingferStrings.themeLight),
              LingferThemeKind.sepia: Text(LingferStrings.themeSepia),
              LingferThemeKind.dark: Text(LingferStrings.themeDark),
            },
            onValueChanged: (value) {
              if (value != null) {
                ref.read(themeKindProvider.notifier).setTheme(value);
              }
            },
          ),
          const SizedBox(height: LingferTokens.space24),
          LingferPrimaryButton(
            label: LingferStrings.addToVocab,
            icon: CupertinoIcons.bookmark_fill,
            onPressed: () {},
          ),
          const SizedBox(height: LingferTokens.space12),
          LingferSecondaryButton(
            label: LingferStrings.markAsKnown,
            icon: CupertinoIcons.check_mark_circled,
            onPressed: () {},
          ),
          const SizedBox(height: LingferTokens.space16),
          LingferSurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Text(
                      'ubiquitous',
                      style: TextStyle(
                        fontFamily: LingferTokens.bodySerifFamily,
                        color: palette.ink,
                        fontSize: LingferTokens.fontSizePageTitle,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: LingferTokens.space8),
                    const LingferLevelBadge(label: LingferStrings.levelCet6),
                    const SizedBox(width: LingferTokens.space8),
                    const LingferLevelBadge(
                      label: LingferStrings.levelGre,
                      highlighted: true,
                    ),
                  ],
                ),
                const SizedBox(height: LingferTokens.space8),
                Text(
                  '无所不在的；普遍存在的',
                  style: TextStyle(
                    color: palette.inkSecondary,
                    fontSize: LingferTokens.fontSizeBody,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: LingferTokens.space16),
          Row(
            children: <Widget>[
              const SizedBox(
                width: 112,
                child: GeneratedBookCover(
                  title: 'Pride and Prejudice',
                  author: 'Jane Austen',
                ),
              ),
              const SizedBox(width: LingferTokens.space16),
              Expanded(
                child: LingferSecondaryButton(
                  label: LingferStrings.dictionarySenseLabel,
                  onPressed: () {
                    LingferBottomSheetShell.show<void>(
                      context: context,
                      builder: (_) => LingferBottomSheetShell(
                        title: 'ubiquitous',
                        child: Text(
                          'His ubiquitous influence was felt by all the family.',
                          style: TextStyle(
                            fontFamily: LingferTokens.bodySerifFamily,
                            color: palette.ink,
                            fontSize: LingferTokens.defaultReaderFontSize,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
