import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../test/features/vocab/notebook_fixture.dart';
import 'capture.dart';

void main() {
  setUpAll(preparePreviewFonts);
  for (final (name, platform, size, scale) in [
    ('phone', TargetPlatform.iOS, const Size(390, 812), 1.0),
    ('narrow', TargetPlatform.android, const Size(320, 640), 1.4),
    ('zoom', TargetPlatform.android, const Size(312, 640), 2.0),
    ('wide', TargetPlatform.iOS, const Size(740, 325), 1.6),
  ]) {
    testWidgets('notebook $name', (tester) async {
      try {
        await showNotebook(
          tester,
          platform: platform,
          size: size,
          scale: scale,
          boundary: previewBoundary,
        );
        await capture(tester, 'notebook-$name');
        await clickNotebook(tester, notebookSearch);
        await notebookInput(tester, 'station');
        await capture(tester, 'search-$name');
        tester.view.viewInsets = FakeViewPadding(
          bottom: size.height < 400 ? 145 : 250,
        );
        await capture(tester, 'search-ime-$name');
      } finally {
        await closeNotebook(tester);
      }
    });
  }
}
