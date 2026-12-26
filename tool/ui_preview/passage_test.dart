import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/strings.dart';
import '../../test/features/reader/passage_fixture.dart';
import 'capture.dart';

void main() {
  setUpAll(preparePreviewFonts);
  for (final (name, platform, size, scale) in [
    ('phone', TargetPlatform.iOS, const Size(390, 812), 1.0),
    ('narrow', TargetPlatform.android, const Size(320, 640), 1.4),
    ('zoom', TargetPlatform.android, const Size(308, 640), 2.0),
    ('wide', TargetPlatform.iOS, const Size(740, 320), 1.6),
  ]) {
    testWidgets('passage $name', (tester) async {
      final fixture = PassageFixture();
      await fixture.mount(
        tester,
        platform: platform,
        size: size,
        scale: scale,
        holdFirst: true,
        boundary: previewBoundary,
      );
      await capture(tester, 'passage-$name');
      await tapPassage(tester, find.text(LingferStrings.aiPassageGuide));
      await capture(tester, 'passage-guide-$name');
    });
  }
}
