import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/features/importer/data/import_service.dart';
import 'package:lingfer/features/importer/domain/parsed_document.dart';
import 'package:lingfer/features/lexicon/data/lexicon_repository.dart';
import 'package:lingfer/features/reader/ui/glossed_paragraph_text.dart';
import 'package:lingfer/features/reader/ui/reader_screen.dart';

final story = List.generate(
  4,
  (i) => List.generate(
    5,
    (j) => '[$i.$j] The river runs west. She waited on the bank.',
  ).join(' '),
);
Future<void> seed(
  AppDatabase db, {
  bool horizontal = true,
  String format = 'epub',
}) async {
  await ImportService(booksDao: db.booksDao).persistParsedDocument(
    bookId: 'test',
    filePath: 'book.$format',
    sourceType: format,
    parsed: ParsedDocument(
      title: 'Take the River Home',
      author: 'Sample',
      chapters: [
        for (var i = 0; i < story.length; i++)
          ParsedChapter(title: 'Chapter ${i + 1}', paragraphs: [story[i]]),
      ],
    ),
  );
  if (horizontal) await db.booksDao.setHorizontalPaging('test', true);
}

Future<void> open(
  WidgetTester tester,
  AppDatabase db, {
  AiClient? ai,
  ReaderScreen? screen,
  bool settle = true,
  double scale = 1,
  bool reduce = false,
  Size size = const Size(360, 660),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        // Exercise the shipped dictionary even without path_provider in a widget test.
        lexiconDataSourceProvider.overrideWith((ref) async {
          final lexicon = SqliteLexiconRepository.openFile(
            dbPath: 'assets/lexicon/lexicon.db',
            stopwords: const {'the', 'on', 'she'},
          );
          ref.onDispose(lexicon.close);
          return lexicon;
        }),
        if (ai != null) aiClientProvider.overrideWithValue(ai),
      ],
      child: MaterialApp(
        theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.dark),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            disableAnimations: reduce,
          ),
          child: child!,
        ),
        home: screen ?? const ReaderScreen(bookId: 'test'),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    for (int i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 25));
    }
  }
}

GlossedParagraphText visible(WidgetTester tester) => tester
    .widgetList<GlossedParagraphText>(find.byType(GlossedParagraphText))
    .first;
Future<void> close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, Finder widget) async {
  await tester.tap(widget);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}
