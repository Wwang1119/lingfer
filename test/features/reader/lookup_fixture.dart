import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/features/lexicon/data/lexicon_repository.dart';
import 'package:lingfer/features/lexicon/domain/lexicon_models.dart';
import 'package:lingfer/features/reader/domain/reading_mode.dart';
import 'package:lingfer/features/reader/ui/reader_sheets.dart';

const fixtureWord = TappedWordContext(
  lemma: 'bank',
  surface: 'bank',
  sentence: 'They sat on the river bank.',
  paragraphId: 'first',
  entry: LexiconEntry(
    word: 'bank',
    phonetic: 'bæŋk',
    level: 3,
    frq: 500,
    shortZh: '银行',
    fullZh: 'n. 银行，河岸，储备\nv. 存钱，堆积',
  ),
);

Future<AppDatabase> mountLookup(
  WidgetTester tester, {
  Size size = const Size(320, 640),
  double scale = 2,
  TargetPlatform platform = TargetPlatform.android,
  bool prefetched = true,
  GlobalKey? boundary,
  bool failHistory = false,
  bool failSave = false,
  bool failMark = false,
  bool failLoad = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  final db = AppDatabase.inMemory();
  final client = AiClient(
    vocabDao: db.vocabDao,
    proxyUrl: 'https://api.lingfer.cn/v1/ai',
    appSecret: 'fixture',
    httpClient: MockClient((_) async => fail('Lookup must stay offline')),
  );
  addTearDown(() async {
    tester.view.reset();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    client.dispose();
    await db.close();
  });
  await tester.runAsync(() async {
    for (final table in [
      if (failHistory) 'vocab_profiles',
      if (failSave) 'vocab_entries',
      if (failMark) 'known_words',
    ]) {
      await db.customStatement(
        "CREATE TRIGGER fail_$table BEFORE INSERT ON $table BEGIN SELECT RAISE(ABORT,'no space'); END;",
      );
    }
    if (failLoad) {
      await db.customStatement(
        'ALTER TABLE known_words RENAME TO detached_known',
      );
    }
  });
  await tester.pumpWidget(
    RepaintBoundary(
      key: boundary,
      child: ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          aiClientProvider.overrideWithValue(client),
          lexiconDataSourceProvider.overrideWith(
            (_) async => InMemoryLexiconDataSource(
              entries: {'bank': fixtureWord.entry!},
              forms: {},
            ),
          ),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: LingferAppTheme.buildMaterialTheme(
            platform == TargetPlatform.iOS
                ? LingferThemeKind.light
                : LingferThemeKind.sepia,
          ).copyWith(platform: platform),
          home: Scaffold(
            body: Center(
              child: Consumer(
                builder: (context, ref, _) => TextButton(
                  onPressed: () => openReaderWordLookupSheet(
                    context: context,
                    ref: ref,
                    bookId: 'book',
                    wordCtx: fixtureWord,
                    savedVocabLemmas: const {},
                    activeMode: ReadingMode.study,
                    paragraphs: const [],
                    helper: null,
                    onTranslateParagraphFromLookup: (_) {},
                    overridePrefetchedSense: prefetched ? 'n. 河岸' : null,
                  ),
                  child: const Text('bank'),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('bank'));
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  return db;
}

Future<void> revealLookup(WidgetTester tester, Finder target) async {
  await Scrollable.ensureVisible(tester.element(target), alignment: .5);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  expect(target.hitTestable(), findsOneWidget);
}
