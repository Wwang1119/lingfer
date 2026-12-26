import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/features/vocab/ui/vocab_context_card_and_edit.dart';
import 'package:lingfer/features/vocab/ui/vocab_detail_sheet.dart';
import 'package:lingfer/features/vocab/ui/vocab_list_widgets.dart';
import 'package:lingfer/features/vocab/ui/review_screen.dart';
import 'package:lingfer/features/vocab/ui/vocab_source_picker_sheet.dart';
import 'package:lingfer/shared/widgets/android_adaptive_nav.dart';
import 'package:lingfer/shared/widgets/ios_native_bottom_bar.dart';
import 'notebook_fixture.dart';

void main() {
  final answer = find.byKey(const Key('review_prompt_sentence_richtext'));
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      '$platform finds the secondary usage, displays it first and preserves the primary',
      (tester) async {
        try {
          final db = await showNotebook(
            tester,
            platform: platform,
            size: const Size(390, 812),
            scale: 1,
          );
          await clickNotebook(tester, notebookSearch);
          await notebookInput(tester, 'sTATion');
          expect(find.text(LingferVocabStrings.resultCount(1)), findsOneWidget);
          expect(find.text('银行'), findsOneWidget);
          expect(
            find.text('The town had two banks near the station.'),
            findsOneWidget,
          );
          await clickNotebook(tester, find.text('bank'));
          final first = tester
              .widgetList<VocabContextCard>(find.byType(VocabContextCard))
              .first;
          expect(first.contextRow.bookId, 'book-1');
          expect(first.contextRow.isPrimary, isFalse);
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(find.byType(VocabDetailSheet), findsNothing);
          expect(find.text('银行'), findsOneWidget);
          expect(
            (await db.vocabDao.getVocabWithSourceByLemma(
              'bank',
            ))!.primaryContext!.bookId,
            'book-0',
          );
          await clickNotebook(tester, find.text(LingferStrings.cancel).first);
          expect(find.text('河岸'), findsOneWidget);
          expect(tester.takeException(), isNull);
        } finally {
          await closeNotebook(tester);
        }
      },
    );

    testWidgets(
      '$platform fast edits never offer actions for stale results and filters can be cleared',
      (tester) async {
        try {
          await showNotebook(
            tester,
            platform: platform,
            size: const Size(360, 738),
            scale: 1.25,
          );
          await clickNotebook(tester, notebookSearch);
          await notebookInput(tester, 'station');
          await tester.enterText(notebookField, 'remark');
          await tester.pump(const Duration(milliseconds: 30));
          expect(find.byType(VocabEntryTile), findsNothing);
          await notebookInput(tester, '   BRIDGE  ');
          expect(find.text('河岸'), findsOneWidget);
          expect(find.text('银行'), findsNothing);
          await notebookInput(tester, 'autumn');
          expect(find.text(LingferVocabStrings.noMatches), findsOneWidget);
          await clickNotebook(
            tester,
            find.text(LingferStrings.vocabTabMasteredLabel),
          );
          expect(
            find.byKey(const Key('known_word_tile_autumn')),
            findsOneWidget,
          );
          expect(find.text('mist'), findsNothing);
          await clickNotebook(
            tester,
            find.byKey(const Key('vocab_source_chip_book-0')),
          );
          expect(find.text(LingferVocabStrings.noMatches), findsOneWidget);
          await clickNotebook(
            tester,
            find.text(LingferVocabStrings.clearFilters),
          );
          expect(find.text('mist'), findsOneWidget);
          expect(
            find.byKey(const Key('known_word_tile_autumn')),
            findsOneWidget,
          );
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(notebookField, findsNothing);
          expect(notebookSearch, findsOneWidget);
          expect(tester.takeException(), isNull);
        } finally {
          await closeNotebook(tester);
        }
      },
    );

    testWidgets(
      '$platform source search opens the chosen usage, never the default book',
      (tester) async {
        try {
          await showNotebook(
            tester,
            platform: platform,
            size: const Size(320, 660),
            scale: 1.5,
            many: true,
          );
          await clickNotebook(tester, sourcePicker);
          expect(find.byType(VocabSourcePickerSheet), findsOneWidget);
          final field = find.byType(CupertinoSearchTextField);
          await tester.enterText(field, '不存在');
          await tester.pumpAndSettle();
          expect(find.text(LingferVocabStrings.noResults), findsOneWidget);
          await tester.enterText(field, '傲慢');
          await tester.pumpAndSettle();
          await clickNotebook(
            tester,
            find.byKey(const Key('review_source_option_book-1')),
          );
          expect(
            tester
                .widget<ReviewScreen>(find.byType(ReviewScreen))
                .sourceFilterKey,
            'book-1',
          );
          expect(
            tester.widget<RichText>(answer).text.toPlainText(),
            contains('near the station.'),
          );
          expect(tester.takeException(), isNull);
        } finally {
          await closeNotebook(tester);
        }
      },
    );
  }

  for (final (platform, size, keyboard, scale) in [
    (TargetPlatform.iOS, const Size(740, 325), 145.0, 1.6),
    (TargetPlatform.android, const Size(312, 640), 250.0, 2.0),
    (TargetPlatform.android, const Size(738, 326), 150.0, 1.6),
  ]) {
    testWidgets(
      '$platform $size keyboard leaves the first result unobstructed',
      (tester) async {
        try {
          await showNotebook(
            tester,
            platform: platform,
            size: size,
            scale: scale,
          );
          await clickNotebook(tester, notebookSearch);
          tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
          await tester.pumpAndSettle();
          await notebookInput(tester, 'station');
          expect(find.byType(AndroidM3BottomNavBar), findsNothing);
          expect(find.byType(IosNativeBottomBar), findsNothing);
          expect(notebookField.hitTestable(), findsOneWidget);
          final word = find.text('bank');
          expect(word.hitTestable(), findsOneWidget);
          expect(
            tester.getBottomLeft(word).dy,
            lessThan(size.height - keyboard),
          );
          tester.view.resetViewInsets();
          await tester.pumpAndSettle();
          expect(
            find.text(LingferStrings.vocabTabLearningLabel),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        } finally {
          await closeNotebook(tester);
        }
      },
    );
  }

  testWidgets(
    're-tapping the notebook tab scrolls a long result set to the top',
    (tester) async {
      try {
        await showNotebook(
          tester,
          platform: TargetPlatform.android,
          size: const Size(360, 738),
          scale: 1,
          many: true,
        );
        await tester.drag(
          find.byType(VocabEntryTile).first,
          const Offset(0, -860),
        );
        await tester.pumpAndSettle();
        expect(notebookSearch.hitTestable(), findsNothing);
        await tester.tap(find.text(LingferStrings.tabVocab).last);
        await tester.pumpAndSettle();
        expect(notebookSearch.hitTestable(), findsOneWidget);
      } finally {
        await closeNotebook(tester);
      }
    },
  );
}
