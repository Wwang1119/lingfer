import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/strings.dart';
import '../../test/features/reader/lookup_fixture.dart';
import 'capture.dart';

void main() {
  setUpAll(preparePreviewFonts);
  for (final (name, platform, size, scale, online) in [
    ('phone', TargetPlatform.iOS, const Size(390, 812), 1.0, true),
    ('narrow', TargetPlatform.android, const Size(320, 640), 1.4, false),
    ('zoom', TargetPlatform.android, const Size(308, 640), 2.0, true),
    ('wide', TargetPlatform.iOS, const Size(740, 320), 1.6, true),
  ]) {
    testWidgets('lookup $name', (tester) async {
      await mountLookup(
        tester,
        platform: platform,
        size: size,
        scale: scale,
        prefetched: online,
        boundary: previewBoundary,
      );
      await capture(tester, 'lookup-$name');
      await revealLookup(tester, find.text(LingferStrings.markAsKnown));
      await capture(tester, 'lookup-actions-$name');
    });
  }
}
