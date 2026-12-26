import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/features/lexicon/data/lexicon_repository.dart';
import 'package:lingfer/features/reader/ui/reader_screen.dart';
import 'package:lingfer/features/vocab/data/vocab_service.dart';
import 'package:lingfer/features/vocab/ui/review_screen.dart';
import '../learning_sync/learning_journal_test.dart'
    show vocabulary, addEdition;

Future<AppDatabase> mountReview(
  WidgetTester tester, {
  required TargetPlatform platform,
  required Size size,
  required double scale,
  GlobalKey? boundary,
  bool second = false,
}) async {
  final db = AppDatabase.inMemory();
  addTearDown(db.close);
  final svc = vocabulary(db);
  const title = 'The Wind in the Willows · 柳林风声';
  const sentence = 'They sat on the bank and watched the boats go by.';
  await addEdition(db, 'home', text: sentence);
  await db.update(db.books).write(const BooksCompanion(title: Value(title)));
  await svc.saveWordToVocab(
    lemma: 'bank',
    surface: 'bank',
    sentence: sentence,
    bookId: 'home',
    paragraphId: 'home-p',
    dictSense: 'n. 银行，河岸',
    contextSense: '河岸',
    senseSource: 'user',
  );
  await svc.saveWordToVocab(
    lemma: 'bank',
    surface: 'bank',
    sentence: 'She took a temporary job at the bank.',
    bookId: 'town',
    paragraphId: 'town-p',
    dictSense: '银行',
    contextSense: second ? '' : '银行',
    allowAdditionalContext: true,
  );
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(() {
    tester.view.reset();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => ReviewScreen(
          sourceFilterKey: second ? 'town' : 'home',
          sourceFilterTitle: second ? 'Town' : title,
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
  final theme = platform == TargetPlatform.android
      ? LingferThemeKind.dark
      : LingferThemeKind.light;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        vocabServiceProvider.overrideWithValue(svc),
        lexiconDataSourceProvider.overrideWith(
          (_) async => InMemoryLexiconDataSource(),
        ),
      ],
      child: RepaintBoundary(
        key: boundary,
        child: MaterialApp.router(
          theme: LingferAppTheme.buildMaterialTheme(
            theme,
          ).copyWith(platform: platform),
          debugShowCheckedModeBanner: false,
          routerConfig: router,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return db;
}
