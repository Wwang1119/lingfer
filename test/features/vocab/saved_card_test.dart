import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/core/db/tables.dart';
import 'package:lingfer/core/db/vocab_dao.dart';
import 'package:lingfer/features/vocab/data/vocab_service.dart';
import 'package:lingfer/features/vocab/ui/vocab_screen.dart';

import '../learning_sync/learning_journal_test.dart' show save, vocabulary;

void main() {
  late AppDatabase db;
  late VocabService svc;
  Future<VocabWithSource> getCard() async =>
      (await db.vocabDao.getAllVocabWithSource()).single;
  setUp(() async {
    db = AppDatabase.inMemory();
    await save(db);
    svc = vocabulary(db);
  });
  tearDown(() async {
    await db.close();
  });

  test(
    'a new example or simultaneous status change invalidates stale actions',
    () async {
      final card = await getCard();
      await svc.saveWordToVocab(
        lemma: 'bank',
        surface: 'bank',
        sentence: 'She works at the bank.',
        bookId: 'other',
        paragraphId: 'b2',
        dictSense: '银行',
        contextSense: '银行',
        senseSource: 'user',
        allowAdditionalContext: true,
      );
      await expectLater(
        svc.deleteSavedCard(card),
        throwsA(isA<ReviewSnapshotChanged>()),
      );
      final current = await getCard();
      expect(current.contexts, hasLength(2));
      await svc.toggleSavedCard(current);
      await expectLater(
        svc.toggleSavedCard(current),
        throwsA(isA<ReviewSnapshotChanged>()),
      );
      expect((await getCard()).isMastered, isTrue);
    },
  );

  test(
    'removing a saved card never revokes an independent known word',
    () async {
      await svc.markWordKnownOrMastered('bank');
      final current = await getCard();
      await svc.deleteSavedCard(current);
      expect(await db.vocabDao.getAllVocabWithSource(), isEmpty);
      expect(await db.select(db.reviewStates).get(), isEmpty);
      expect(await db.select(db.vocabContexts).get(), isEmpty);
      final known = (await db.vocabDao.getStandaloneKnownProfiles()).single;
      expect(known.legacyVocabId, isNull);
      expect(known.userState, VocabProfileUserState.known);
      await svc.undoMarkWordKnown('bank');
      expect(await db.vocabDao.getKnownLemmas(), isEmpty);
      await expectLater(svc.relearnVocabEntry(current.entry), throwsStateError);
      expect(await db.vocabDao.getAllVocabWithSource(), isEmpty);
    },
  );

  test(
    'relearning repairs a missing schedule even for a legacy card',
    () async {
      await svc.markWordKnownOrMastered('bank');
      await db.delete(db.reviewStates).go();
      final card = await getCard();
      expect(card.reviewState, isNull);
      await svc.toggleSavedCard(card);
      final due = await db.vocabDao.getDueReviews(asOf: DateTime.now());
      expect(due.single.entry.id, card.entry.id);
      expect(due.single.reviewState!.intervalDays, 0);
      expect(await db.vocabDao.getKnownLemmas(), isEmpty);
    },
  );

  test('standalone known words need no per-word query parameters', () async {
    await svc.markWordKnownOrMastered('bank');
    await db.batch((batch) {
      batch.insertAll(db.knownWords, [
        for (var i = 0; i < 5000; i++)
          KnownWordsCompanion.insert(
            lemma: 'word$i',
            markedAt: DateTime(2026, 1, 1).add(Duration(minutes: i)),
          ),
      ]);
    });
    final known = await db.vocabDao.getStandaloneKnownProfiles();
    expect(known, hasLength(5000));
    expect(known.first.lemma, 'word4999');
    expect(known.last.lemma, 'word0');
    expect(known.any((row) => row.lemma == 'bank'), isFalse);
  });

  testWidgets(
    'swiping requires confirmation and rolls back when SQLite rejects deletion',
    (tester) async {
      await db.customStatement(
        '''CREATE TRIGGER deny_delete BEFORE DELETE ON vocab_entries BEGIN
        SELECT RAISE(ABORT, 'local failure');
      END;''',
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.light),
            home: const VocabScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> swipe() async {
        await tester.drag(find.byType(Dismissible), const Offset(-750, 0));
        await tester.pumpAndSettle();
        expect(
          find.text(LingferStrings.removeCardTitle('bank')),
          findsOneWidget,
        );
      }

      try {
        await swipe();
        await tester.tap(find.text(LingferStrings.cancel));
        await tester.pumpAndSettle();
        expect(find.text('bank'), findsOneWidget);
        await swipe();
        await tester.tap(find.text(LingferStrings.delete));
        await tester.pumpAndSettle();
        expect(find.text(LingferStrings.vocabLocalWriteFailed), findsOneWidget);
        await tester.tap(find.text(LingferStrings.confirm));
        await tester.pumpAndSettle();
        final after = await getCard();
        expect(after.contexts, hasLength(1));
        expect(after.reviewState, isNotNull);
        await db.customStatement('DROP TRIGGER deny_delete');
        await swipe();
        await tester.tap(find.text(LingferStrings.delete));
        await tester.pumpAndSettle();
        expect(find.text('bank'), findsNothing);
        expect(await db.vocabDao.getAllVocabWithSource(), isEmpty);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      }
    },
  );
}
