import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/legacy_strings.dart';
import 'package:lingfer/app/theme/tokens.dart';

import '../../test/features/library/legacy_ui_fixture.dart';
import 'capture.dart';

void main() {
  setUpAll(preparePreviewFonts);
  for (final (name, platform, size, scale, theme) in [
    (
      'phone',
      TargetPlatform.iOS,
      const Size(390, 812),
      1.0,
      LingferThemeKind.light,
    ),
    (
      'compact',
      TargetPlatform.android,
      const Size(320, 640),
      1.6,
      LingferThemeKind.dark,
    ),
    (
      'wide',
      TargetPlatform.android,
      const Size(736, 320),
      1.1,
      LingferThemeKind.sepia,
    ),
  ]) {
    testWidgets('guest recovery $name', (tester) async {
      final ui = RecoveryFixture();
      await ui.mount(
        tester,
        platform,
        size: size,
        scale: scale,
        theme: theme,
        boundary: previewBoundary,
      );
      await capture(tester, 'recovery-$name');
      await ui.press(tester, find.byKey(const Key('legacy_item_1')));
      await capture(tester, 'recovery-document-$name');
      await ui.press(tester, find.bySemanticsLabel(LegacyStrings.close).first);
      await tester.pumpAndSettle();
      await ui.press(tester, find.byKey(const Key('legacy_item_2')));
      await capture(tester, 'recovery-scan-$name');
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
