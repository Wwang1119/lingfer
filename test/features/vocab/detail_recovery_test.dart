import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/core/db/vocab_dao.dart';
import 'package:lingfer/features/vocab/ui/vocab_fix_word_dialog.dart';

import 'detail_fixture.dart';

void main() {
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      '$platform allows cancel and confirmed last-example removal, then restores a manual example',
      (tester) async {
        final (db, item) = await mountVocabDetail(
          tester,
          platform: platform,
          size: const Size(320, 620),
          scale: 2,
          second: false,
        );
        final id = item.primaryContext!.id;
        final remove = find.byKey(ValueKey('delete_ctx_$id'));
        try {
          expect(tester.takeException(), isNull);
          expect(tester.getSize(remove).height, greaterThanOrEqualTo(48));
          await tapDetail(tester, remove);
          expect(find.text(LingferStrings.cancel), findsOneWidget);
          await tapDetail(tester, find.text(LingferStrings.cancel));
          expect(remove, findsOneWidget);
          await tapDetail(tester, remove);
          await tapDetail(tester, find.text(LingferStrings.delete));
          expect(
            (await db.vocabDao.getContextsForVocab(item.entry.id)),
            isEmpty,
          );
          await tapDetail(
            tester,
            find.byKey(const Key('vocab_detail_edit_no_context')),
          );
          tester.view.viewInsets = const FakeViewPadding(bottom: 310);
          await tester.pumpAndSettle();
          final field = find.byKey(const Key('vocab_edit_sentence_field'));
          await revealDetail(tester, field);
          await tester.enterText(field, 'The bank had already closed.');
          await tester.pumpAndSettle();
          await tapDetail(
            tester,
            find.byKey(const Key('vocab_edit_save_button')),
          );
          tester.view.resetViewInsets();
          await tester.pumpAndSettle();
          final saved = (await db.vocabDao.getAllVocabWithSource()).single;
          expect(saved.entry.sentence, 'The bank had already closed.');
          expect(saved.primaryContext?.sentence, saved.entry.sentence);
          expect(saved.primaryContext!.isPrimary, isTrue);
          expect(saved.reviewState, item.reviewState);
          expect(
            find.byKey(const Key('vocab_detail_edit_no_context')),
            findsNothing,
          );
          expect(tester.takeException(), isNull);
        } finally {
          await unmountDetail(tester);
        }
      },
    );

    testWidgets(
      '$platform prevents overflow with the keyboard in a landscape word correction sheet',
      (tester) async {
        await mountVocabDetail(
          tester,
          platform: platform,
          size: const Size(682, 325),
          scale: 1.8,
          sheet: (item) => VocabFixWordSheet(entry: item.entry),
        );
        try {
          tester.view.viewInsets = const FakeViewPadding(bottom: 168);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final button = find.text(LingferStrings.vocabFixApply);
          await revealDetail(tester, button);
          expect(button.hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull);
        } finally {
          await unmountDetail(tester);
        }
      },
    );

    testWidgets(
      '$platform stale delete confirmation does not remove the updated sentence',
      (tester) async {
        final (db, item) = await mountVocabDetail(
          tester,
          platform: platform,
          size: const Size(390, 812),
          scale: 1,
        );
        try {
          final primary = item.primaryContext!;
          final target = find.byKey(ValueKey('delete_ctx_${primary.id}'));
          await tapDetail(tester, target);
          await db.vocabDao.updateVocabSentence(
            vocabId: item.entry.id,
            sentence: 'The bank changed.',
          );
          await tester.pumpAndSettle();
          await tapDetail(tester, find.text(LingferStrings.delete));
          expect(find.text(LingferStrings.vocabEntryChanged), findsOneWidget);
          expect(
            (await db.vocabDao.getContextsForVocab(
              item.entry.id,
            )).first.sentence,
            'The bank changed.',
          );
          expect(tester.takeException(), isNull);
        } finally {
          await unmountDetail(tester);
        }
      },
    );
  }
}
