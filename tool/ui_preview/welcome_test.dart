import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/tokens.dart';
import '../../test/app/shell_fixture.dart';
import 'capture.dart';

void main() {
  setUpAll(preparePreviewFonts);
  for (final (name, platform, theme, size, scale) in [
    (
      'phone',
      TargetPlatform.iOS,
      LingferThemeKind.light,
      const Size(390, 812),
      1.0,
    ),
    (
      'narrow',
      TargetPlatform.android,
      LingferThemeKind.dark,
      const Size(309, 630),
      1.4,
    ),
    (
      'wide',
      TargetPlatform.iOS,
      LingferThemeKind.sepia,
      const Size(740, 320),
      1.5,
    ),
    (
      'zoom',
      TargetPlatform.android,
      LingferThemeKind.light,
      const Size(320, 640),
      2.0,
    ),
  ]) {
    testWidgets('Welcome $name', (tester) async {
      try {
        await showShell(
          tester,
          platform: platform,
          size: size,
          scale: scale,
          theme: theme,
          boundary: previewBoundary,
          welcome: true,
          catalog: true,
        );
        await capture(tester, 'language-$name');
        for (final (title, screen) in [
          (LingferStrings.langEnglish, 'goal'),
          (LingferStrings.levelCet4, 'density'),
          (LingferStrings.nextStep, 'starter'),
        ]) {
          final button = find.text(title);
          await Scrollable.ensureVisible(tester.element(button), alignment: .4);
          await tester.pumpAndSettle();
          expect(button.hitTestable(), findsOneWidget);
          await tester.tap(button);
          await capture(tester, '$screen-$name');
        }
        await tester.tap(find.byKey(const Key('onboarding_exit')));
        await capture(tester, 'empty-$name');
      } finally {
        debugDefaultTargetPlatformOverride = null;
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      }
    });
  }
}
