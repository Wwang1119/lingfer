import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/features/settings/ui/settings_language_sheet.dart';

import '../../test/app/shell_fixture.dart';
import 'capture.dart';

void main() {
  setUpAll(preparePreviewFonts);
  for (final (name, platform, theme, size, scale, language) in [
    (
      'phone',
      TargetPlatform.iOS,
      LingferThemeKind.light,
      const Size(390, 812),
      1.0,
      'ja',
    ),
    (
      'narrow',
      TargetPlatform.android,
      LingferThemeKind.dark,
      const Size(320, 640),
      1.5,
      'eu',
    ),
    (
      'wide',
      TargetPlatform.android,
      LingferThemeKind.sepia,
      const Size(760, 340),
      1.2,
      'zh',
    ),
    (
      'zoom',
      TargetPlatform.iOS,
      LingferThemeKind.sepia,
      const Size(320, 640),
      2.0,
      'zh',
    ),
  ]) {
    testWidgets('language picker $name', (tester) async {
      try {
        await showShell(
          tester,
          platform: platform,
          size: size,
          scale: scale,
          theme: theme,
          boundary: previewBoundary,
          empty: true,
        );
        await tester.tap(find.text(LingferStrings.tabSettings).last);
        await tester.pumpAndSettle();
        final row = find.byType(SettingsSourceLanguageRow);
        await Scrollable.ensureVisible(tester.element(row), alignment: .12);
        await tester.pumpAndSettle();
        await tester.tap(row);
        await tester.pumpAndSettle();
        final choice = find.byKey(Key('settings_lang_option_$language'));
        if (choice.hitTestable().evaluate().isEmpty) {
          await Scrollable.ensureVisible(tester.element(choice), alignment: .5);
          await tester.pumpAndSettle();
        }
        await capture(tester, 'languages-$name');
        await tester.tap(choice);
        await tester.pumpAndSettle();
        final preview = find.byKey(const Key('language-preview-original'));
        await Scrollable.ensureVisible(tester.element(preview), alignment: .32);
        await tester.pumpAndSettle();
        await capture(tester, 'language-sample-$name');
      } finally {
        debugDefaultTargetPlatformOverride = null;
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      }
    });
  }
}
