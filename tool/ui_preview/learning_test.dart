import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/features/learning_sync/domain/learning_controller.dart';
import 'package:lingfer/features/learning_sync/ui/learning_sheet.dart';

import '../../test/features/learning_sync/learning_journal_test.dart' show save;
import '../../test/features/learning_sync/sync_fixture.dart';
import 'capture.dart';

void main() {
  setUpAll(preparePreviewFonts);
  testWidgets('inspect the actual consent sheet before any upload', (
    tester,
  ) async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final root = Directory.systemTemp.createTempSync('learning_preview_');
    addTearDown(() => root.deleteSync(recursive: true));
    final remote = SyncFixture();
    await save(db);
    final ctrl = remote.controller(db, root);
    addTearDown(ctrl.dispose);
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    try {
      for (final (layout, size, theme, scale) in [
        ('phone', const Size(390, 812), LingferThemeKind.light, 1.0),
        ('compact', const Size(320, 640), LingferThemeKind.dark, 1.4),
        ('landscape', const Size(790, 375), LingferThemeKind.sepia, 1.0),
      ]) {
        debugDefaultTargetPlatformOverride = layout == 'phone'
            ? TargetPlatform.iOS
            : TargetPlatform.android;
        tester.view.physicalSize = size;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [learningControllerProvider.overrideWithValue(ctrl)],
            child: previewApp(
              kind: theme,
              scale: scale,
              child: const Scaffold(
                body: SafeArea(child: SettingsLearningCard()),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('learning_sync_card')));
        await capture(tester, 'learning-$layout');
        final choose = find.byKey(const Key('learning_choose'));
        await tester.ensureVisible(choose);
        await tester.tap(choose);
        await capture(tester, 'consent-$layout');
        expect(remote.enabled, isFalse);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      }
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
