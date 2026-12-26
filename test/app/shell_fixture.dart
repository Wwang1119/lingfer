import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/app.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/features/importer/data/import_service.dart';
import 'package:lingfer/features/importer/data/v1_migration_service.dart';
import 'package:lingfer/features/importer/domain/parsed_document.dart';
import 'package:lingfer/features/library/data/booklist_repository.dart';
import 'package:lingfer/features/lexicon/data/lexicon_repository.dart';
import 'package:lingfer/features/lexicon/domain/lexicon_models.dart';
import 'package:lingfer/features/onboarding/domain/onboarding_samples.dart';
import 'package:lingfer/features/vocab/data/vocab_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _InitialTheme extends ThemeKindNotifier {
  _InitialTheme(this.kind);
  final LingferThemeKind kind;
  @override
  LingferThemeKind build() => kind;
}

Future<void> populateShell(AppDatabase db) async {
  final importer = ImportService(booksDao: db.booksDao);
  final vocab = VocabService(
    vocabDao: db.vocabDao,
    aiClient: AiClient(vocabDao: db.vocabDao, proxyUrl: '', appSecret: ''),
  );
  const words = [
    ('bank', 'She crossed the bridge and sat on the river bank.', '河岸'),
    ('companion', 'My companion turned to the study window.', '同伴，同行者'),
    (
      'extraordinary',
      'An extraordinary scene unfolded before our eyes.',
      '非凡的，异乎寻常的',
    ),
    ('remarkable', 'He was a remarkable man in his time.', '非凡的'),
  ];
  const editions = [
    ('The Adventures of Sherlock Holmes', 'Arthur Conan Doyle'),
    ('傲慢与偏见', '简·奥斯汀'),
    ('A Tale of Two Cities', 'Charles Dickens'),
    ('A Study in Scarlet', 'Arthur Conan Doyle'),
    ('The Picture of Dorian Gray', 'Oscar Wilde'),
  ];
  final now = DateTime.now();
  for (final (index, (title, author)) in editions.indexed) {
    final id = 'book-$index';
    await importer.persistParsedDocument(
      bookId: id,
      filePath: '$id.txt',
      sourceType: 'txt',
      parsed: ParsedDocument(
        title: title,
        author: author,
        chapters: [
          ParsedChapter(
            title: 'Chapter 1',
            paragraphs: [for (final (_, sentence, _) in words) sentence],
          ),
        ],
      ),
    );
    if (index != 0) continue;
    final paragraphs = await db.readerDao.getParagraphsForBookPaginated(
      bookId: id,
      limit: 4,
      offset: 0,
    );
    await db.booksDao.updateReadingProgress(
      bookId: id,
      paragraphId: paragraphs[1].id,
      progressPercent: 0.42,
      openedAt: now,
    );
    for (final (i, (lemma, sentence, meaning)) in words.indexed) {
      await vocab.saveWordToVocab(
        lemma: lemma,
        surface: lemma,
        sentence: sentence,
        bookId: id,
        paragraphId: paragraphs[i].id,
        dictSense: meaning,
        contextSense: meaning,
        senseSource: 'user',
        now: now.subtract(Duration(days: 2, minutes: i)),
      );
    }
  }
}

Future<void> showShell(
  WidgetTester tester, {
  required TargetPlatform platform,
  required Size size,
  required double scale,
  required LingferThemeKind theme,
  GlobalKey? boundary,
  bool empty = false,
  bool welcome = false,
  bool catalog = false,
  SharedPreferences? preferences,
}) async {
  final db = AppDatabase.inMemory();
  debugDefaultTargetPlatformOverride = platform;
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  final pad = size.width > size.height
      ? const FakeViewPadding(left: 40, right: 24, bottom: 18)
      : const FakeViewPadding(top: 32, bottom: 22);
  tester.view.padding = pad;
  tester.view.viewPadding = pad;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(() async {
    tester.view.reset();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    debugDefaultTargetPlatformOverride = null;
    await db.close();
  });
  if (!empty && !welcome) await tester.runAsync(() => populateShell(db));
  SharedPreferences? prefs = preferences;
  if (welcome) {
    SharedPreferences.setMockInitialValues({});
    prefs = await tester.runAsync(SharedPreferences.getInstance);
  }
  List<BooklistItem> items = const [];
  if (catalog) {
    final repo = BooklistRepository(
      importService: ImportService(booksDao: db.booksDao),
    );
    addTearDown(repo.dispose);
    items = (await tester.runAsync(repo.loadCatalog))!;
  }
  await tester.pumpWidget(
    RepaintBoundary(
      key: boundary,
      child: ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          themeKindProvider.overrideWith(() => _InitialTheme(theme)),
          v1MigrationBannerProvider.overrideWith((_) async => 0),
          if (preferences != null)
            v1MigrationReportProvider.overrideWith(
              (_) async => const V1MigrationReport(),
            ),
          if (prefs != null) sharedPreferencesProvider.overrideWithValue(prefs),
          if (welcome)
            lexiconDataSourceProvider.overrideWith(
              (_) async => InMemoryLexiconDataSource(
                entries: Map<String, LexiconEntry>.of(
                  onboardingFallbackEntries,
                ),
                forms: Map<String, String>.of(onboardingFallbackForms),
              ),
            ),
          booklistCatalogProvider.overrideWith((_) async => items),
        ],
        child: const LingferApp(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
