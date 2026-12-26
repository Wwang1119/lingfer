import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lingfer/features/importer/data/import_service.dart';
import 'package:lingfer/features/library/ui/library_pickers.dart';
import 'package:lingfer/features/reader/ui/reader_screen.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/core/db/vocab_dao.dart';
import 'package:lingfer/features/lexicon/data/lexicon_repository.dart';
import 'package:lingfer/features/vocab/data/vocab_service.dart';
import 'package:lingfer/features/vocab/ui/vocab_detail_sheet.dart';
import 'package:lingfer/shared/widgets/widgets.dart';

import '../learning_sync/learning_journal_test.dart'
    show addEdition, save, vocabulary;

Future<(AppDatabase, VocabWithSource)> mountVocabDetail(
  WidgetTester tester, {
  required TargetPlatform platform,
  required Size size,
  required double scale,
  GlobalKey? boundary,
  bool second = true,
  bool missing = false,
  LibraryFilePicker? picker,
  VoidCallback? onImportRead,
  Widget Function(VocabWithSource item)? sheet,
}) async {
  final db = AppDatabase.inMemory();
  addTearDown(db.close);
  await addEdition(db, 'home');
  await (db.update(db.books)).write(
    const BooksCompanion(title: Value('The Wind in the Willows · 柳林风声')),
  );
  await save(
    db,
    book: missing ? 'lost' : 'home',
    paragraph: missing ? 'lost-p' : 'home-p',
  );
  final svc = vocabulary(db);
  if (second) {
    await svc.saveWordToVocab(
      lemma: 'bank',
      surface: 'bank',
      sentence: 'She took a temporary job at the bank.',
      bookId: 'another',
      paragraphId: 'p-2',
      dictSense: '银行',
      contextSense: '银行，金融机构',
      senseSource: 'ai',
      allowAdditionalContext: true,
    );
  }
  final item = (await db.vocabDao.getAllVocabWithSource()).single;
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(() {
    tester.view.reset();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });
  final theme = platform == TargetPlatform.android
      ? LingferThemeKind.dark
      : LingferThemeKind.light;
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                key: const Key('open_sheet'),
                onPressed: () => LingferBottomSheetShell.show<void>(
                  context: context,
                  builder: (_) =>
                      sheet?.call(item) ?? VocabDetailSheet(item: item),
                ),
                child: const Text('bank'),
              ),
            ),
          ),
        ),
      ),
      GoRoute(
        path: '/reader/:bookId',
        builder: (context, state) => ReaderScreen(
          bookId: state.pathParameters['bookId']!,
          initialParagraphId: state.uri.queryParameters['paragraphId'],
          initialHighlightWord: state.uri.queryParameters['word'],
          initialWordOffset: int.tryParse(
            state.uri.queryParameters['at'] ?? '',
          ),
        ),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        if (picker != null) libraryFilePickerProvider.overrideWithValue(picker),
        if (onImportRead != null)
          importServiceProvider.overrideWith((ref) {
            onImportRead();
            return ImportService(booksDao: ref.watch(booksDaoProvider));
          }),
        vocabServiceProvider.overrideWithValue(svc),
        lexiconDataSourceProvider.overrideWith(
          (_) async => InMemoryLexiconDataSource(),
        ),
      ],
      child: RepaintBoundary(
        key: boundary,
        child: MaterialApp.router(
          debugShowCheckedModeBanner: false,
          theme: LingferAppTheme.buildMaterialTheme(
            theme,
          ).copyWith(platform: platform),
          routerConfig: router,
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const Key('open_sheet')));
  await tester.pumpAndSettle();
  return (db, item);
}

Future<void> revealDetail(WidgetTester tester, Finder findable) async {
  await tester.ensureVisible(findable);
  await tester.pumpAndSettle();
}

Future<void> tapDetail(WidgetTester tester, Finder findable) async {
  await revealDetail(tester, findable);
  await tester.tap(findable);
  await tester.pumpAndSettle();
}

Future<void> unmountDetail(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}
