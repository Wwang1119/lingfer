import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/core/db/vocab_dao.dart';
import 'package:lingfer/core/storage/app_preferences.dart';
import 'package:lingfer/features/importer/data/pdf_importer.dart';
import 'package:lingfer/features/importer/domain/pdf_page_layout.dart';
import 'package:lingfer/features/lexicon/data/lexicon_repository.dart';
import 'package:lingfer/features/lexicon/domain/lexicon_models.dart';
import 'package:lingfer/features/reader/data/reader_signal_providers.dart';
import 'package:lingfer/features/reader/domain/pdf_page_gloss_controller.dart';
import 'package:lingfer/features/settings/data/reading_prefs.dart';
import 'package:lingfer/features/vocab/data/review_schedule.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../vocab/l2_vocab_profile_domain_test.dart' show buildL2TestLexicon;

class _Slides extends PdfImporter {
  final latePage = Completer<void>();
  @override
  Future<List<PdfPageDimension>> getDocumentPageSizes(String path) async =>
      List.filled(14, const PdfPageDimension(width: 600, height: 200));

  @override
  Future<Uint8List?> renderPagePng({
    required String path,
    required int pageIndex,
    double width = 1080,
  }) async => Uint8List(1);

  @override
  Future<PdfPageLayoutData> extractPageLayout({
    required String path,
    required int pageIndex,
    String languageCode = 'en',
  }) async {
    if (pageIndex == 4) await latePage.future;
    final word = pageIndex == 0 ? 'significant' : 'cohort';
    return PdfPageLayoutData(
      pageIndex: pageIndex,
      pageText: word,
      words: [
        PdfWordBox(
          surface: word,
          x: .1,
          y: .1,
          w: .1,
          h: .02,
          clearanceAbove: .02,
        ),
      ],
    );
  }
}

void main() {
  final boundary = DateTime(2026, 12, 26, 4);
  final before = boundary.subtract(const Duration(seconds: 1));
  late AppDatabase db;
  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'lingfer.v2.adaptive_gloss_enabled': true,
    });
    prefs = await SharedPreferences.getInstance();
    db = AppDatabase.inMemory();
    for (final lemma in ['significant', 'unrelated']) {
      for (final day in [12, 24]) {
        await db.vocabDao.upsertActiveLookupProfile(
          lemma: lemma,
          now: DateTime(2026, 12, day, 8),
        );
      }
    }
  });
  tearDown(() => db.close());

  testWidgets(
    'expiry, resume and writes refresh only the excerpt, without recording lookups',
    (tester) async {
      var now = before;
      final profile = await db.vocabDao.getVocabProfile('significant');
      final scope = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          sharedPreferencesProvider.overrideWithValue(prefs),
          reviewClockProvider.overrideWithValue(() => now),
          lexiconDataSourceProvider.overrideWith(
            (_) async => buildL2TestLexicon(),
          ),
        ],
      );
      final view = scope.listen(
        previewSignalsProvider('Significant result.'),
        (_, _) {},
      );
      Future<void> expectDays(int? days) async {
        for (var i = 0; i < 25; i++) {
          await tester.pump();
          final data = view.read().asData?.value;
          if (data != null && data['significant']?.lookupDays14d == days) break;
          await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        }
        final data = view.read().requireValue;
        expect(data.containsKey('unrelated'), isFalse);
        if (days == null) {
          expect(data, isEmpty);
        } else {
          expect(data['significant']?.lookupDays14d, days);
          expect(data['significant']?.needsExtraHelp, days >= 2);
        }
      }

      try {
        await expectDays(2);
        now = boundary;
        await tester.pump(const Duration(seconds: 1));
        await expectDays(1);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        now = DateTime(2027, 1, 8, 9);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await expectDays(0);
        expect(await db.vocabDao.getVocabProfile('significant'), profile);
        await db.vocabDao.upsertActiveLookupProfile(
          lemma: 'significant',
          now: now,
        );
        await expectDays(1);
        final notifier = scope.read(readingPrefsProvider.notifier);
        await notifier.setReadingLanguage(ReadingLanguage.japanese);
        await expectDays(null);
        expect(scope.read(readerSignalInputsProvider), isNull);
        await notifier.setReadingLanguage(ReadingLanguage.english);
        await expectDays(1);
        await notifier.setAdaptiveGlossEnabled(false);
        await expectDays(null);
        expect(scope.read(readerSignalInputsProvider), isNull);
        view.close();
        // Let Riverpod release the excerpt, revision and day listeners.
        await tester.pump(const Duration(milliseconds: 1));
        await tester.pump(const Duration(milliseconds: 1));
        expect(scope.exists(readerStudyDayProvider), isFalse);
      } finally {
        scope.dispose();
      }
    },
  );

  testWidgets(
    'no dictionary or database is needed for disabled personalization',
    (tester) async {
      final scope = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWith((_) => fail('database opened')),
          lexiconDataSourceProvider.overrideWith(
            (_) async => fail('dictionary opened'),
          ),
        ],
      );
      try {
        expect(
          await scope.read(previewSignalsProvider('Significant.').future),
          isEmpty,
        );
        expect(scope.exists(readerStudyDayProvider), isFalse);
      } finally {
        scope.dispose();
      }
    },
  );

  test(
    'late neighboring PDF slide and navigation back to a cached page preserve signals',
    () async {
      var now = before;
      final slides = _Slides();
      final dictionary = buildL2TestLexicon();
      final reader = PdfPageGlossController(
        pdfPath: 'slides.pdf',
        pdfImporter: slides,
        fallbackParagraphs: const [],
        vocabDao: db.vocabDao,
        signalSource: () => (now: now, lexicon: dictionary),
      );
      addTearDown(reader.dispose);
      await reader.initDocumentSizes();
      List<PdfWordOverlayItem> overlays({bool adaptive = true}) =>
          reader.buildOverlaysForPage(
            pageIndex: 0,
            userLevel: 4,
            density: GlossDensity.medium,
            glossEnabled: true,
            knownLemmas: const {},
            vocabLemmas: const {},
            lexicon: dictionary,
            adaptiveEnabled: adaptive,
            personalBoostLemmas: adaptive ? const {} : const {'significant'},
          );
      Future<void> render(int page) =>
          reader.ensurePageLoaded(page, onUpdated: () {});
      Future<void> waitFor(bool Function() condition) async {
        for (var i = 0; i < 60 && !condition(); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 2));
        }
        expect(condition(), isTrue);
      }

      reader.setDisplayRange(0, 3);
      await render(0);
      await render(4);
      await waitFor(() => overlays().isNotEmpty);
      expect(overlays().single.lemma, 'significant');
      expect(overlays(adaptive: false), isEmpty);
      slides.latePage.complete();
      await waitFor(() => reader.cachedPageLayout(4) != null);
      await reader.refreshWindowSignals(centerPage: 4);
      expect(overlays().single.lemma, 'significant');
      reader.setDisplayRange(8, 8);
      await render(8);
      await waitFor(() => reader.cachedPageLayout(8) != null);
      await reader.refreshWindowSignals(centerPage: 8);
      expect(overlays(), isEmpty);
      reader.setDisplayRange(0, 0);
      await render(0);
      expect(overlays().single.lemma, 'significant');
      now = boundary;
      await reader.refreshWindowSignals(centerPage: 0);
      expect(overlays(), isEmpty);
    },
  );
}
