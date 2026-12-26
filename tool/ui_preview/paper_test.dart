import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/features/paper_guide/data/paper_indexer.dart';
import 'package:lingfer/features/paper_guide/ui/paper_guide_sheet.dart';

import '../../test/features/paper_guide/paper_fixture.dart';
import 'capture.dart';

void main() {
  setUpAll(preparePreviewFonts);
  testWidgets(
    'inspect local paper clues with fragment links and scope selection',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final book = await addPaper(db);
      addTearDown(tester.view.reset);
      tester.view.devicePixelRatio = 1;
      try {
        for (final (layout, size, theme, scale) in [
          ('phone', const Size(390, 812), LingferThemeKind.sepia, 1.0),
          ('compact', const Size(320, 640), LingferThemeKind.dark, 1.4),
          ('landscape', const Size(760, 340), LingferThemeKind.light, 1.35),
        ]) {
          debugDefaultTargetPlatformOverride = layout == 'phone'
              ? TargetPlatform.iOS
              : TargetPlatform.android;
          tester.view.physicalSize = size;
          await tester.pumpWidget(
            previewApp(
              kind: theme,
              scale: scale,
              child: Scaffold(
                body: Align(
                  alignment: Alignment.bottomCenter,
                  child: PaperGuideSheet(
                    book: book,
                    repository: PaperIndexer(db),
                    visit: PaperVisit(),
                    pageCount: () async => 10,
                  ),
                ),
              ),
            ),
          );
          await capture(tester, 'paper-$layout');
          await tester.tap(find.text('章节'));
          await capture(tester, 'sections-$layout');
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
        }
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );
}
