import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/features/reader/ui/connected_word_lookup_sheet.dart';
import 'lookup_fixture.dart';

void main() {
  final save = find.text(LingferStrings.addToVocab);
  final known = find.byKey(const Key('word_lookup_known_or_undo_button'));
  testWidgets('history write failure leaves dictionary and card reachable', (
    tester,
  ) async {
    await mountLookup(tester, failHistory: true);
    expect(find.text(fixtureWord.entry!.fullZh), findsOneWidget);
    expect(find.text('n. 河岸'), findsOneWidget);
    await revealLookup(tester, find.text(LingferLookupStrings.historyFailed));
    await revealLookup(tester, known);
  });

  testWidgets(
    'a read error can recover inside the card without changing study state',
    (tester) async {
      final db = await mountLookup(tester, failLoad: true, prefetched: false);
      final retry = find.text(LingferLookupStrings.retry);
      await revealLookup(tester, retry);
      expect(find.text(LingferLookupStrings.readFailed), findsOneWidget);
      expect(find.text(fixtureWord.entry!.fullZh), findsOneWidget);
      await tester.runAsync(
        () => db.customStatement(
          'ALTER TABLE detached_known RENAME TO known_words',
        ),
      );
      await tester.tap(retry);
      await tester.pumpAndSettle();
      await revealLookup(tester, save);
      expect(known, findsOneWidget);
      expect(retry, findsNothing);
      expect(
        await tester.runAsync(() => db.vocabDao.getAllVocabWithSource()),
        isEmpty,
      );
    },
  );

  for (final mark in [true, false]) {
    testWidgets(
      'failed ${mark ? "known" : "save"} stays open, repeated taps after retry commit exactly once',
      (tester) async {
        final db = await mountLookup(
          tester,
          platform: TargetPlatform.iOS,
          size: const Size(740, 320),
          failMark: mark,
          failSave: !mark,
        );
        final target = mark ? known : save;
        await revealLookup(tester, target);
        await tester.tap(target);
        await tester.pumpAndSettle();
        expect(find.text(LingferLookupStrings.writeFailed), findsOneWidget);
        expect(
          await tester.runAsync(() => db.vocabDao.getKnownLemmas()),
          isEmpty,
        );
        expect(
          await tester.runAsync(() => db.vocabDao.getAllVocabWithSource()),
          isEmpty,
        );
        await tester.runAsync(
          () => db.customStatement(
            mark
                ? 'DROP TRIGGER fail_known_words'
                : 'DROP TRIGGER fail_vocab_entries',
          ),
        );
        await revealLookup(tester, target);
        await tester.tap(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(ConnectedWordLookupSheet), findsNothing);
        if (mark) {
          expect(await tester.runAsync(() => db.vocabDao.getKnownLemmas()), {
            'bank',
          });
        } else {
          final rows = await tester.runAsync(
            () => db.vocabDao.getAllVocabWithSource(),
          );
          expect(rows, hasLength(1));
          expect(rows!.single.contexts, hasLength(1));
          expect(rows.single.entry.contextSense, 'n. 河岸');
        }
      },
    );
  }

  testWidgets(
    'a concurrent known mark must not be overridden by an older lookup',
    (tester) async {
      final db = await mountLookup(tester);
      await tester.runAsync(
        () => db.vocabDao.markWordKnown('bank', DateTime.now()),
      );
      await revealLookup(tester, save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.text(LingferLookupStrings.changed), findsOneWidget);
      expect(await tester.runAsync(() => db.vocabDao.getKnownLemmas()), {
        'bank',
      });
      expect(
        await tester.runAsync(() => db.vocabDao.getAllVocabWithSource()),
        isEmpty,
      );
    },
  );
}
