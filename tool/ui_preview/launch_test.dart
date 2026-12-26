import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/launch_surface.dart';

import 'capture.dart';

void main() {
  setUpAll(preparePreviewFonts);
  for (final (name, kind, size, scale) in [
    ('storage', LaunchFailure.storage, const Size(390, 812), 1.0),
    ('prefs', LaunchFailure.preferences, const Size(320, 630), 2.0),
    ('wide', LaunchFailure.storage, const Size(730, 326), 2.0),
  ]) {
    testWidgets('startup recovery $name', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.platformBrightnessTestValue = scale == 1
          ? Brightness.light
          : Brightness.dark;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        RepaintBoundary(
          key: previewBoundary,
          child: LaunchSurface(failure: kind, onRetry: () {}),
        ),
      );
      await tester.pumpAndSettle();
      await capture(tester, 'launch-$name');
      final retry = find.byKey(const Key('launch_retry'));
      expect(retry.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
