import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/features/reader/ui/reader_contents_sheet.dart';
import 'package:lingfer/features/settings/data/reading_prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'reader_widget_harness.dart';

void main() {
  const platforms = TargetPlatformVariant({
    TargetPlatform.iOS,
    TargetPlatform.android,
  });
  testWidgets(
    'page tap, short drag cancel, swipe, chapter turns and restart preserve original text',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      await seed(db);
      await open(tester, db, scale: 1.2);
      expect(find.byKey(const Key('reader_horizontal_pages')), findsOneWidget);
      final first = visible(tester);
      expect(first.sourceOffset, 0);
      await tester.timedDragFrom(
        const Offset(220, 340),
        const Offset(-42, 0),
        const Duration(milliseconds: 420),
      );
      await tester.pumpAndSettle();
      expect(visible(tester).text, first.text);
      await tester.timedDragFrom(
        const Offset(290, 330),
        const Offset(-210, 0),
        const Duration(milliseconds: 310),
      );
      await tester.pumpAndSettle();
      expect(visible(tester).sourceOffset, first.text.length);
      await tap(tester, find.byKey(const Key('reader_margin_previous')));
      expect(visible(tester).text, first.text);
      final pages = <String>[first.text];
      while (find.text('已读完本书').evaluate().isEmpty) {
        await tap(tester, find.byKey(const Key('reader_margin_next')));
        pages.add(visible(tester).text);
        if (pages.length > 40) fail('No end reached');
      }
      expect(pages.join(), story.join());
      for (final part in pages.reversed.skip(1).take(4)) {
        await tap(tester, find.byTooltip('上一页'));
        expect(visible(tester).text, part);
      }
      final anchor = visible(tester);
      await close(tester);
      final saved = await db.booksDao.getBookById('test');
      expect(saved?.progressOffset, anchor.sourceOffset);
      expect(saved?.progressParagraphId, anchor.paragraphId);
      await open(tester, db, reduce: true, size: const Size(660, 320));
      expect(visible(tester).sourceOffset, anchor.sourceOffset);
      expect(visible(tester).paragraphId, anchor.paragraphId);
      await tap(tester, find.byTooltip('下一页'));
      expect(visible(tester).text, isNot(anchor.text));
      await close(tester);
    },
    variant: platforms,
  );

  testWidgets(
    'Aa layout switches from default scrolling, previews/reset and preserves a mid-paragraph bookmark',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      await seed(db, horizontal: false, format: 'txt');
      await open(tester, db, size: const Size(320, 620));
      expect(find.byKey(const Key('reader_horizontal_pages')), findsNothing);
      Future<void> panel({bool vertical = false, bool contents = false}) async {
        await tester.tapAt(
          vertical ? const Offset(3, 310) : const Offset(160, 597),
        );
        await tester.pumpAndSettle();
        await tap(
          tester,
          find.byKey(
            Key(
              contents
                  ? 'reader_toolbar_toc_button'
                  : 'reader_toolbar_typography_button',
            ),
          ),
        );
      }

      await panel(vertical: true);
      expect(find.byKey(const Key('reader_layout_preview')), findsOneWidget);
      await tap(tester, find.text('左右翻页'));
      expect(find.byKey(const Key('reader_horizontal_pages')), findsOneWidget);
      await tap(tester, find.byTooltip('下一页'));
      final here = visible(tester);
      expect(here.sourceOffset, greaterThan(0));
      await panel(contents: true);
      expect(
        tester
            .widget<ReaderContentsSheet>(find.byType(ReaderContentsSheet))
            .location
            .offset,
        here.sourceOffset,
      );
      await tap(tester, find.text('书签'));
      await tap(tester, find.byKey(const Key('reader_add_bookmark')));
      expect(
        (await db.readerDao.getBookmarks('test')).single.textOffset,
        here.sourceOffset,
      );
      await tester.tapAt(const Offset(4, 10));
      await tester.pumpAndSettle();
      final button = find.byKey(const Key('reader_toolbar_typography_button'));
      if (button.hitTestable().evaluate().isEmpty) {
        await panel();
      } else {
        await tap(tester, button);
      }
      await tap(tester, find.text('22'));
      final reset = find.byKey(const Key('reset_reader_layout'));
      await tester.ensureVisible(reset);
      await tester.pumpAndSettle();
      await tap(tester, find.text('宽'));
      await tap(tester, find.text('舒展'));
      expect(visible(tester).sourceOffset, here.sourceOffset);
      expect(visible(tester).fontSize, 22);
      await tap(tester, reset);
      expect(visible(tester).fontSize, LingferTokens.defaultReaderFontSize);
      await tester.ensureVisible(find.text('上下滚动'));
      await tester.pumpAndSettle();
      await tap(tester, find.text('上下滚动'));
      expect(find.byKey(const Key('reader_horizontal_pages')), findsNothing);
      await close(tester);
      final saved = await db.booksDao.getBookById('test');
      expect(saved?.horizontalPaging, isFalse);
      expect(saved!.progressOffset, closeTo(here.sourceOffset, 18));
    },
    variant: platforms,
  );

  test(
    'layout settings persist with clamping and reset without changing reading modes',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      ProviderContainer container() => ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      final initial = container();
      final ctrl = initial.read(readingPrefsProvider.notifier);
      await ctrl.setNewBookDefaultMode('study');
      await ctrl.setReaderFontSize(22);
      await ctrl.setPageLayout(spacing: -9, margin: 9);
      initial.dispose();
      final restored = container();
      addTearDown(restored.dispose);
      expect(restored.read(readingPrefsProvider).spacingStep, -1);
      expect(restored.read(readingPrefsProvider).readerMargin, 32);
      await restored
          .read(readingPrefsProvider.notifier)
          .setPageLayout(reset: true);
      final next = restored.read(readingPrefsProvider);
      expect(next.spacingStep, 0);
      expect(next.readerMargin, 24);
      expect(next.readerFontSize, LingferTokens.defaultReaderFontSize);
      expect(next.newBookDefaultMode, 'study');
    },
  );
}
