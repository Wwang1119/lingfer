import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';

/// Settings tab screen allowing theme switching and debug component preview.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = LingferAppTheme.paletteOf(context);
    final currentKind = ref.watch(themeKindProvider);

    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(LingferTokens.space24),
          children: <Widget>[
            Text(
              LingferStrings.tabSettings,
              style: TextStyle(
                color: palette.ink,
                fontSize: LingferTokens.fontSizeLargeTitle,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: LingferTokens.space24),
            LingferSurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    LingferStrings.themeLabel,
                    style: TextStyle(
                      color: palette.ink,
                      fontSize: LingferTokens.fontSizeCardTitle,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: LingferTokens.space12),
                  CupertinoSlidingSegmentedControl<LingferThemeKind>(
                    groupValue: currentKind,
                    children: const <LingferThemeKind, Widget>{
                      LingferThemeKind.light: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: LingferTokens.space12,
                        ),
                        child: Text(LingferStrings.themeLight),
                      ),
                      LingferThemeKind.sepia: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: LingferTokens.space12,
                        ),
                        child: Text(LingferStrings.themeSepia),
                      ),
                      LingferThemeKind.dark: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: LingferTokens.space12,
                        ),
                        child: Text(LingferStrings.themeDark),
                      ),
                    },
                    onValueChanged: (value) {
                      if (value != null) {
                        ref.read(themeKindProvider.notifier).setTheme(value);
                      }
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: LingferTokens.space16),
            LingferSurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    LingferStrings.privacyAndAbout,
                    style: TextStyle(
                      color: palette.ink,
                      fontSize: LingferTokens.fontSizeCardTitle,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: LingferTokens.space8),
                  Text(
                    LingferStrings.privacySummary,
                    style: TextStyle(
                      color: palette.inkSecondary,
                      fontSize: LingferTokens.fontSizeCaption,
                    ),
                  ),
                ],
              ),
            ),
            if (kDebugMode) ...<Widget>[
              const SizedBox(height: LingferTokens.space16),
              LingferSecondaryButton(
                label: LingferStrings.debugComponentGallery,
                icon: CupertinoIcons.paintbrush,
                onPressed: () => context.push(LingferRoutes.debugComponents),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
