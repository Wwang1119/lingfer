import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/legacy_strings.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/features/library/ui/legacy_recovery_sheet.dart';

import 'legacy_ui_fixture.dart';

void main() {
  final oldWord = find.byKey(const Key('legacy_item_1'));
  final oldScan = find.byKey(const Key('legacy_item_2'));
  final save = find.byKey(const Key('legacy_save_doc'));
  final ocr = find.byKey(const Key('legacy_scan_rebuild'));

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets(
      '$platform reopen a dismissed file, retry a missing source and distinguish cancellation from success',
      (tester) async {
        final f = RecoveryFixture();
        f.files.available = false;
        await f.mount(tester, platform);
        await f.press(tester, oldWord);
        expect(find.textContaining('/sensitive/'), findsNothing);
        expect(find.text(LegacyStrings.unavailable), findsOneWidget);
        expect(save, findsNothing);
        f.files.available = true;
        await f.press(tester, find.text(LegacyStrings.retry));
        f.files.skip = true;
        await f.press(tester, save);
        expect(find.text(LegacyStrings.cancelled), findsOneWidget);
        f.files.skip = false;
        f.files.fail = true;
        await f.press(tester, save);
        expect(find.text(LegacyStrings.failed), findsOneWidget);
        expect(find.textContaining('/sensitive/'), findsNothing);
        f.files.fail = false;
        await f.press(tester, save);
        expect(find.text(LegacyStrings.saved), findsOneWidget);
        expect(f.files.copies, [
          '97916cbd_notes.docx',
          '97916cbd_notes.docx',
          '97916cbd_notes.docx',
        ]);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(oldWord, findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
    testWidgets(
      '$platform save only page 3, cancel once and reconstruct available pages with their original labels',
      (tester) async {
        final f = RecoveryFixture();
        await f.mount(tester, platform);
        await f.press(tester, oldScan);
        expect(find.text(LegacyStrings.scanSummary(2, 3)), findsOneWidget);
        await f.press(tester, find.byKey(const Key('legacy_photo_3')));
        expect(f.files.copies, ['p3.jpg']);
        expect(find.text(LegacyStrings.pageSaved(3)), findsOneWidget);
        expect(f.reads, isEmpty);
        await f.press(tester, ocr);
        await f.press(tester, find.text(LingferStrings.cancel));
        expect(f.reads, isEmpty);
        await f.press(tester, ocr);
        await f.press(tester, find.text(LegacyStrings.start));
        expect(find.text(LegacyStrings.recovered), findsOneWidget);
        expect(f.reads, ['p1.jpg', 'p3.jpg']);
        final copy = (await f.db.booksDao.getAllBooks()).single;
        expect(copy.title, LegacyStrings.copyTitle('课堂扫描册'));
        expect(
          (await f.db.readerDao.getChaptersForBook(
            copy.id,
          )).map((c) => c.title),
          ['Page 1', 'Page 3'],
        );
        expect(find.textContaining('/sensitive/'), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
    testWidgets(
      '$platform account switch cancels live recognition and hides the guest originals',
      (tester) async {
        final f = RecoveryFixture();
        await f.mount(tester, platform);
        f.pending = Completer<String>();
        await f.press(tester, oldScan);
        await f.press(tester, ocr);
        await f.press(tester, find.text(LegacyStrings.start));
        expect(f.reads, ['p1.jpg']);
        await f.switchShelf(tester);
        f.pending!.complete('Cancelled');
        await tester.pumpAndSettle();
        expect(f.reads, ['p1.jpg']);
        expect(find.byType(LegacyRecoverySheet), findsNothing);
        expect(find.byKey(const Key('settings_legacy_recovery')), findsNothing);
        expect(await f.db.booksDao.getAllBooks(), isEmpty);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
