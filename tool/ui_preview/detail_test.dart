import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../test/features/vocab/detail_fixture.dart';
import 'capture.dart';

void main() {
  setUpAll(preparePreviewFonts);
  for (final (name, platform, size, scale) in [
    ('phone', TargetPlatform.iOS, const Size(390, 812), 1.0),
    ('narrow', TargetPlatform.android, const Size(320, 640), 1.4),
    ('zoom', TargetPlatform.android, const Size(312, 640), 2.0),
    ('wide', TargetPlatform.iOS, const Size(740, 325), 1.6),
  ]) {
    testWidgets('vocabulary detail $name', (tester) async {
      final (_, item) = await mountVocabDetail(
        tester,
        platform: platform,
        size: size,
        scale: scale,
        boundary: previewBoundary,
      );
      try {
        await capture(tester, 'detail-$name');
        final id = item.primaryContext!.id;
        await revealDetail(tester, find.byKey(ValueKey('delete_ctx_$id')));
        await capture(tester, 'example-$name');
        await tapDetail(tester, find.byKey(ValueKey('edit_ctx_$id')));
        await capture(tester, 'example-edit-$name');
      } finally {
        await unmountDetail(tester);
      }
    });
  }
}
