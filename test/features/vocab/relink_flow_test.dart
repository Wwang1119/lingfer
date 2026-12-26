import 'dart:async';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/features/library/ui/library_pickers.dart';
import 'package:lingfer/features/reader/ui/reader_screen.dart';
import 'package:lingfer/features/vocab/ui/vocab_detail_sheet.dart';

import '../learning_sync/learning_journal_test.dart' show addEdition, save;
import 'detail_fixture.dart';

class _Picker implements LibraryFilePicker {
  final result = Completer<String?>();
  int calls = 0;
  @override
  Future<String?> pickVerifiedBookFile() {
    calls++;
    return result.future;
  }
}

void main() {
  final shelf = find.byKey(const Key('missing_source_shelf_button'));
  final local = find.byKey(const Key('missing_source_relink_button'));
  final filter = find.byType(CupertinoSearchTextField);

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets(
      '$platform verified direct source closes only the detail page',
      (tester) async {
        final (_, item) = await mountVocabDetail(
          tester,
          platform: platform,
          size: const Size(360, 670),
          scale: 1.35,
        );
        try {
          await tapDetail(
            tester,
            find.byKey(ValueKey('jump_ctx_source_${item.primaryContext!.id}')),
          );
          expect(
            tester
                .widget<ReaderScreen>(find.byType(ReaderScreen))
                .initialWordOffset,
            10,
          );
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(find.byType(VocabDetailSheet), findsNothing);
          expect(find.byKey(const Key('open_sheet')), findsOneWidget);
          expect(tester.takeException(), isNull);
        } finally {
          await unmountDetail(tester);
        }
      },
    );

    testWidgets(
      '$platform recovery checks a shelf copy before returning to the reader',
      (tester) async {
        final (db, item) = await mountVocabDetail(
          tester,
          platform: platform,
          size: const Size(320, 640),
          scale: 1.6,
          second: false,
          missing: true,
        );
        try {
          await addEdition(db, 'wrong', text: 'The river bank is not green.');
          await (db.update(db.books)..where((t) => t.id.equals('wrong'))).write(
            const BooksCompanion(
              title: Value('Other edition'),
              author: Value('Robin Dale'),
            ),
          );
          final jump = find.byKey(
            ValueKey('jump_ctx_source_${item.primaryContext!.id}'),
          );
          await tapDetail(tester, jump);
          await tapDetail(tester, shelf);
          await tester.enterText(filter, 'Missing title');
          await tester.pumpAndSettle();
          expect(find.text(LingferVocabStrings.noResults), findsOneWidget);
          await tester.enterText(filter, 'DALE');
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('source_book_home')), findsNothing);
          await tapDetail(tester, find.byKey(const Key('source_book_wrong')));
          expect(
            find.text(LingferStrings.relinkNoReliableMatch),
            findsOneWidget,
          );
          expect((await db.vocabDao.getVocabByLemma('bank'))!.bookId, 'lost');
          await tapDetail(tester, shelf);
          tester.view.viewInsets = const FakeViewPadding(bottom: 305);
          await tester.enterText(filter, '柳林');
          await tester.pumpAndSettle();
          await tapDetail(tester, find.byKey(const Key('source_book_home')));
          tester.view.resetViewInsets();
          await tester.pumpAndSettle();
          final result = (await db.vocabDao.getAllVocabWithSource()).single;
          expect(result.primaryContext!.bookId, 'home');
          expect(result.reviewState, item.reviewState);
          expect(await db.booksDao.getAllBooks(), hasLength(2));
          final reader = tester.widget<ReaderScreen>(find.byType(ReaderScreen));
          expect(reader.initialParagraphId, 'home-p');
          expect(
            reader.initialWordOffset,
            'The river bank is green.'.indexOf('bank'),
          );
          expect(find.byType(VocabDetailSheet), findsNothing);
          expect(tester.takeException(), isNull);
        } finally {
          await unmountDetail(tester);
        }
      },
    );

    testWidgets(
      '$platform canceling the picker releases the sheet without changing the source',
      (tester) async {
        final picker = _Picker();
        final (db, item) = await mountVocabDetail(
          tester,
          platform: platform,
          size: const Size(640, 330),
          scale: 1.4,
          second: false,
          missing: true,
          picker: picker,
        );
        try {
          await tapDetail(
            tester,
            find.byKey(ValueKey('jump_ctx_source_${item.primaryContext!.id}')),
          );
          await revealDetail(tester, local);
          await tester.tap(local);
          await tester.pump();
          await tester.tap(local);
          await tester.pump();
          expect(picker.calls, 1);
          picker.result.complete(null);
          await tester.pumpAndSettle();
          await tapDetail(tester, shelf);
          await tapDetail(tester, find.text(LingferStrings.cancel));
          expect((await db.vocabDao.getVocabByLemma('bank'))!.bookId, 'lost');
          expect(tester.takeException(), isNull);
        } finally {
          await unmountDetail(tester);
        }
      },
    );
  }

  testWidgets(
    'a delayed file result from one database cannot enter another profile',
    (tester) async {
      final picker = _Picker();
      var imports = 0;
      final (db, item) = await mountVocabDetail(
        tester,
        platform: TargetPlatform.android,
        size: const Size(390, 812),
        scale: 1,
        missing: true,
        onImportRead: () => imports++,
        picker: picker,
      );
      final scope = ProviderScope.containerOf(
        tester.element(find.byType(VocabDetailSheet)),
        listen: false,
      );
      // Both executors are independent, in-memory stores for different profiles.
      final previous = driftRuntimeOptions.dontWarnAboutMultipleDatabases;
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      final next = AppDatabase.inMemory();
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = previous;
      addTearDown(next.close);
      await save(next, book: 'private');
      try {
        await tapDetail(
          tester,
          find.byKey(ValueKey('jump_ctx_source_${item.primaryContext!.id}')),
        );
        await revealDetail(tester, local);
        await tester.tap(local);
        await tester.pump();
        final initial = tester
            .widget<ProviderScope>(find.byType(ProviderScope).first)
            .overrides;
        scope.updateOverrides([
          appDatabaseProvider.overrideWithValue(next),
          ...initial.skip(1),
        ]);
        await tester.pump();
        picker.result.complete('/no-file-selected-from-previous-profile.txt');
        await tester.pumpAndSettle();
        expect(imports, 0);
        expect(find.text(LingferVocabStrings.importFailed), findsNothing);
        expect(await db.booksDao.getAllBooks(), hasLength(1));
        expect(await next.booksDao.getAllBooks(), isEmpty);
        expect((await db.vocabDao.getVocabByLemma('bank'))!.bookId, 'lost');
        expect(
          (await next.vocabDao.getVocabByLemma('bank'))!.bookId,
          'private',
        );
        expect(find.byType(ReaderScreen), findsNothing);
        expect(tester.takeException(), isNull);
      } finally {
        await unmountDetail(tester);
      }
    },
  );
}
