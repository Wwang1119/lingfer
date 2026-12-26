import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lingfer/app/app.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';

import '../../app/shell_fixture.dart';
import '../learning_sync/learning_journal_test.dart' show vocabulary;

final notebookField = find.byKey(const Key('notebook_search_field'));
final notebookSearch = find.byKey(const Key('notebook_search_open'));
final sourcePicker = find.byKey(const Key('vocab_review_by_source_button'));

Future<AppDatabase> showNotebook(
  WidgetTester tester, {
  required TargetPlatform platform,
  required Size size,
  required double scale,
  GlobalKey? boundary,
  bool many = false,
}) async {
  await showShell(
    tester,
    platform: platform,
    size: size,
    scale: scale,
    theme: platform == TargetPlatform.iOS
        ? LingferThemeKind.light
        : LingferThemeKind.dark,
    boundary: boundary,
  );
  final container = ProviderScope.containerOf(
    tester.element(find.byType(LingferApp)),
    listen: false,
  );
  final db = container.read(appDatabaseProvider);
  final service = vocabulary(db);
  await service.saveWordToVocab(
    lemma: 'bank',
    surface: 'banks',
    sentence: 'The town had two banks near the station.',
    contextSense: '银行',
    senseSource: 'user',
    dictSense: 'n. 银行，河岸',
    bookId: 'book-1',
    paragraphId: 'not-in-book',
    allowAdditionalContext: true,
  );
  for (final item in ['mist', 'autumn']) {
    await db.vocabDao.markWordKnown(
      item,
      DateTime.now(),
      bookId: 'book-2',
      bookTitle: 'A Tale of Two Cities',
    );
  }
  if (many) {
    for (int i = 0; i < 24; i++) {
      await service.saveWordToVocab(
        lemma: 'word$i',
        surface: 'word$i',
        sentence: 'This is word$i in a book.',
        bookId: 'story-$i',
        paragraphId: 's-$i',
        dictSense: '词语',
        now: DateTime.now().subtract(Duration(days: 7 + i)),
      );
    }
  }
  await tester.pumpAndSettle();
  await tester.tap(find.text(LingferStrings.tabVocab).last);
  await tester.pumpAndSettle();
  return db;
}

Future<void> notebookInput(WidgetTester tester, String value) async {
  await tester.enterText(notebookField, value);
  await tester.pump(const Duration(milliseconds: 180));
  await tester.pumpAndSettle();
}

Future<void> closeNotebook(WidgetTester tester) async {
  debugDefaultTargetPlatformOverride = null;
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}

Future<void> clickNotebook(WidgetTester tester, Finder target) async {
  await Scrollable.ensureVisible(tester.element(target), alignment: .35);
  await tester.pumpAndSettle();
  expect(target.hitTestable(), findsOneWidget);
  await tester.tap(target);
  await tester.pumpAndSettle();
}
