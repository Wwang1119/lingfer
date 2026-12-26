import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../test/features/vocab/review_fixture.dart';
import '../../test/features/vocab/detail_fixture.dart'
    show tapDetail, unmountDetail;
import 'capture.dart';

void main() {
  setUpAll(preparePreviewFonts);
  for (final (name, platform, size, scale) in [
    ('phone', TargetPlatform.iOS, const Size(390, 812), 1.0),
    ('narrow', TargetPlatform.android, const Size(320, 640), 1.4),
    ('zoom', TargetPlatform.android, const Size(312, 640), 2.0),
    ('wide', TargetPlatform.iOS, const Size(740, 325), 1.6),
  ]) {
    testWidgets('review $name', (tester) async {
      await mountReview(
        tester,
        platform: platform,
        size: size,
        scale: scale,
        boundary: previewBoundary,
      );
      try {
        await capture(tester, 'quiz-$name');
        await tapDetail(tester, find.text('河岸'));
        await capture(tester, 'answer-$name');
      } finally {
        await unmountDetail(tester);
      }
    });
  }
}
