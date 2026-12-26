import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test/features/reader/chapter_search_fixture.dart';
import 'capture.dart';

void main() {
  setUpAll(preparePreviewFonts);
  for (final (name, size, scale, platform) in [
    ('light', const Size(390, 812), 1.0, TargetPlatform.iOS),
    ('dark', const Size(320, 630), 1.55, TargetPlatform.android),
    ('wide', const Size(704, 326), 1.7, TargetPlatform.android),
  ]) {
    testWidgets('long book contents $name', (tester) async {
      await showChapters(
        tester,
        size: size,
        scale: scale,
        onChapter: (_) {},
        platform: platform,
        boundary: previewBoundary,
        extras: name == 'wide',
      );
      await capture(tester, 'toc-$name');
      await tester.enterText(find.byKey(chapterSearch), 'quiet');
      await tester.pumpAndSettle();
      await capture(tester, 'toc-find-$name');
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });
  }
}
