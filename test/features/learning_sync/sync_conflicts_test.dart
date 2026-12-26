import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/features/learning_sync/data/learning_journal.dart';
import 'package:lingfer/features/learning_sync/domain/sync_models.dart';

import 'learning_journal_test.dart' show addEdition, date;
import 'sheet_fixture.dart';
import 'sync_fixture.dart';

String digest(int index) => index.toRadixString(16).padLeft(2, '0') + 'a' * 62;

SyncSnapshot position(
  int index, {
  int revision = 1,
  int? sequence,
  double fraction = .62,
}) => SyncSnapshot(
  kind: 'position',
  key: 'file:${digest(index)}',
  action: 'put',
  revision: revision,
  sequence: sequence ?? index + 1,
  payload: {
    'parser': 1,
    'section': 0,
    'paragraph': 0,
    'offset': 3,
    'page': 2,
    'fraction': fraction,
    'anchor': syncDigest('The river bank is green.'),
  },
);

Future<void> positions(
  LearningJournal log, {
  int count = 13,
  bool progress = false,
}) async {
  final index = count - 1;
  await addEdition(log.db, 'target', digest: digest(index), page: 2);
  if (progress) {
    await log.db.booksDao.updateReadingProgress(
      bookId: 'target',
      paragraphId: 'target-p',
      progressPercent: .4,
      openedAt: date,
      textOffset: 4,
      pdfPage: 2,
      pdfFraction: .17,
    );
  }
  await log.applyPage(sampleEpoch, '', (
    cursor: '$sampleEpoch.$count',
    more: false,
    changes: [for (var i = 0; i < count; i++) position(i)],
  ));
}

void main() {
  const scope = SyncOptions(positions: true);
  final start = find.text('查看需要处理的记录');
  final resume = find.text('从另一台设备的位置继续');
  final keep = find.text('继续本机位置');
  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets(
      '$platform 12 missing editions do not hide a usable thirteenth PDF at two times text size',
      (tester) async {
        final f = SheetFixture(tester, platform: platform);
        await f.open(options: scope, seed: (log) => positions(log));
        final journal = f.control.journal!;
        expect(f.control.summary!.positions, 13);
        await f.press(start);
        for (var page = 0; page < 3; page++) {
          expect(find.text('第 ${page + 1} 组'), findsOneWidget);
          for (var i = 0; i < 4; i++) {
            expect(
              find.text('需要原书 · ${digest(4 * page + i).substring(0, 8)}'),
              findsOneWidget,
            );
          }
          expect(resume, findsNothing);
          if (page == 0) {
            // Remote replacement gets a new rowid. Stable paging cannot repeat it.
            await journal.applyPage(sampleEpoch, '$sampleEpoch.13', (
              cursor: '$sampleEpoch.14',
              more: false,
              changes: [position(1, revision: 2, sequence: 14, fraction: .8)],
            ));
          }
          await f.press(find.text('下一组'));
        }
        expect(find.text('绝密书名'), findsOneWidget);
        expect(find.textContaining('第 3 页，页内 62%'), findsOneWidget);
        expect(keep, findsNothing);
        expect(
          (await f.db.booksDao.getBookById('target'))!.progressPdfPage,
          isNull,
        );
        await f.press(resume);
        await f.press(find.text('采用云端'));
        final book = await f.db.booksDao.getBookById('target');
        expect(book!.progressPdfPage, 2);
        expect(book.progressPdfFraction, .62);
        expect((await journal.summary()).positions, 12);
        expect(find.text('这组记录已处理。'), findsOneWidget);
        await f.press(find.text('上一组'));
        expect(find.text('第 3 组'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('有 12 处阅读位置可接续'), findsWidgets);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      '$platform user sees both PDF positions and an older dialog cannot overwrite later reading',
      (tester) async {
        final f = SheetFixture(tester, platform: platform);
        await f.open(
          options: scope,
          seed: (log) => positions(log, count: 1, progress: true),
        );
        await f.press(start);
        expect(find.textContaining('本机读到第 3 页，页内 17%'), findsOneWidget);
        expect(keep, findsOneWidget);
        await f.press(resume);
        // An import or restore can also affect progress without enqueueing a second operation.
        await f.db.customStatement(
          "UPDATE books SET progress_pdf_fraction=0.31 WHERE id='target'",
        );
        await f.press(find.text('采用云端'));
        expect(find.textContaining('记录已更新'), findsOneWidget);
        expect(find.textContaining('本机读到第 3 页，页内 31%'), findsOneWidget);
        await f.press(keep);
        await f.press(find.text('保留本机'));
        expect(find.text('当前没有需要处理的记录。'), findsOneWidget);
        final op = (await f.control.journal!.nextBatch(sampleEpoch)).single;
        expect(op.payload!['fraction'], .31);
        expect(op.base, 1);
        expect(
          (await f.db.booksDao.getBookById('target'))!.progressPdfFraction,
          .31,
        );
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      '$platform a pending conflict decision is discarded on account switch',
      (tester) async {
        final f = SheetFixture(tester, platform: platform);
        await f.open(options: scope, seed: (log) => positions(log, count: 1));
        await f.press(start);
        await f.press(resume);
        await f.switchSession();
        await f.press(find.text('采用云端'));
        expect(
          (await f.db.booksDao.getBookById('target'))!.progressPdfPage,
          isNull,
        );
        expect((await f.control.journal!.summary()).positions, 1);
        expect(f.other.requests, 0);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
