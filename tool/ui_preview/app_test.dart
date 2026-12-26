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
      const Size(320, 640),
      1.4,
    ),
    (
      'wide',
      TargetPlatform.android,
      LingferThemeKind.sepia,
      const Size(760, 340),
      1.0,
    ),
    (
      'zoom',
      TargetPlatform.iOS,
      LingferThemeKind.sepia,
      const Size(320, 640),
      2.0,
    ),
  ]) {
    testWidgets('App $name', (tester) async {
      try {
        await showShell(
          tester,
          platform: platform,
          size: size,
          scale: scale,
          theme: theme,
          boundary: previewBoundary,
        );
        await capture(tester, 'home-$name');
        await tester.tap(find.text(LingferStrings.tabSettings).last);
        await capture(tester, 'settings-$name');
        await tester.tap(find.text(LingferStrings.tabVocab).last);
        await capture(tester, 'vocab-$name');
        await Scrollable.ensureVisible(
          tester.element(find.text('bank')),
          alignment: .16,
        );
        await capture(tester, 'words-$name');
        final start = find.byKey(const Key('vocab_start_review_button'));
        if (start.evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            start,
            -90,
            scrollable: find.byType(Scrollable).first,
          );
        }
        await Scrollable.ensureVisible(tester.element(start), alignment: .25);
        await tester.pumpAndSettle();
        await tester.tap(start);
        await capture(tester, 'review-$name');
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
  }
}
