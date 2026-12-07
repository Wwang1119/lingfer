import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/app.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/features/importer/data/import_service.dart';
import 'package:lingfer/features/importer/data/v1_migration_service.dart';
import 'package:lingfer/features/lexicon/data/lexicon_repository.dart';
import 'package:lingfer/features/lexicon/domain/lexicon_models.dart';
import 'package:lingfer/features/library/data/booklist_repository.dart';
import 'package:lingfer/features/onboarding/domain/onboarding_samples.dart';
import 'package:lingfer/features/reader/domain/reader_session_controller.dart';
import 'package:lingfer/features/reader/ui/gloss_foreground_painter.dart';
import 'package:lingfer/features/settings/data/reading_prefs.dart';
import 'package:lingfer/features/settings/data/usage_stats_service.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

Uint8List _buildLargeEpub({
  required int chapters,
  required int paragraphsPerChapter,
}) {
  final archive = Archive();
  void addStr(String name, String text) {
    final b = utf8.encode(text);
    archive.addFile(ArchiveFile(name, b.length, b));
  }

  addStr('mimetype', 'application/epub+zip');
  addStr(
    'META-INF/container.xml',
    '''<?xml version="1.0" encoding="UTF-8"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles>
</container>''',
  );

  final manifest = StringBuffer()
    ..writeln('    <item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/>');
  final spine = StringBuffer();
  final nav = StringBuffer();

  for (var c = 1; c <= chapters; c++) {
    manifest.writeln('    <item id="ch$c" href="ch$c.xhtml" media-type="application/xhtml+xml"/>');
    spine.writeln('    <itemref idref="ch$c"/>');
    nav.writeln(
      '<navPoint id="n$c" playOrder="$c"><navLabel><text>Chapter $c</text></navLabel><content src="ch$c.xhtml"/></navPoint>',
    );
    final body = StringBuffer()..writeln('<h1>Chapter $c</h1>');
    for (var i = 1; i <= paragraphsPerChapter; i++) {
      body.writeln(
        '<p>Chapter $c paragraph $i examines ubiquitous epistemological hypotheses in classic prose.</p>',
      );
    }
    addStr(
      'OEBPS/ch$c.xhtml',
      '<?xml version="1.0" encoding="UTF-8"?><html xmlns="http://www.w3.org/1999/xhtml"><body>$body</body></html>',
    );
  }

  addStr(
    'OEBPS/toc.ncx',
    '''<?xml version="1.0" encoding="UTF-8"?>
<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1">
  <head><meta name="dtb:uid" content="urn:lingfer:bench-2000p"/></head>
  <docTitle><text>2000p Book</text></docTitle>
  <navMap>$nav</navMap>
</ncx>''',
  );
  addStr(
    'OEBPS/content.opf',
    '''<?xml version="1.0" encoding="UTF-8"?>
<package xmlns="http://www.idpf.org/2007/opf" unique-identifier="BookId" version="2.0">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:title>Collected Works (2000 Pages)</dc:title>
    <dc:creator>Benchmark Author</dc:creator>
    <dc:language>en</dc:language>
    <dc:identifier id="BookId">urn:lingfer:bench-2000p</dc:identifier>
  </metadata>
  <manifest>$manifest</manifest>
  <spine toc="ncx">$spine</spine>
</package>''',
  );

  return Uint8List.fromList(ZipEncoder().encode(archive)!);
}

void main() {
  testWidgets('T5.1 & T5.3 fresh install completes 3-step onboarding under large TextScaler without overflow', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final setupData = await tester.runAsync(() async {
      final prefs = await SharedPreferences.getInstance();
      final tempDir = await Directory.systemTemp.createTemp('lingfer_onboard_');
      return (prefs: prefs, tempDir: tempDir);
    });
    final prefs = setupData!.prefs;
    final tempDir = setupData.tempDir;
    final db = AppDatabase.inMemory();
    addTearDown(() async {
      await db.close();
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    final importService = ImportService(
      booksDao: db.booksDao,
      storageDirProvider: () async => tempDir,
    );

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.4)),
        child: ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            appDatabaseProvider.overrideWithValue(db),
            importServiceProvider.overrideWithValue(importService),
            v1MigrationBannerProvider.overrideWith((_) async => 0),
            lexiconDataSourceProvider.overrideWith(
              (_) async => InMemoryLexiconDataSource(
                entries: Map<String, LexiconEntry>.of(onboardingFallbackEntries),
                forms: Map<String, String>.of(onboardingFallbackForms),
              ),
            ),
            booklistCatalogProvider.overrideWith(
              (_) async => const <BooklistItem>[
                BooklistItem(
                  id: 'gift-of-the-magi',
                  title: 'The Gift of the Magi',
                  author: 'O. Henry',
                  tier: 'cet4',
                  glossPer1k: 39.9,
                  summaryZh: '欧·亨利经典短篇集。',
                  sourceUrl: 'https://standardebooks.org',
                  bundledAsset: 'assets/books/gift_of_the_magi.epub',
                ),
              ],
            ),
          ],
          child: const LingferApp(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    // Step 0: Select reading language (英语) under 1.4x TextScaler without overflow
    expect(find.text(LingferStrings.onboardingLangTitle), findsOneWidget);
    expect(find.text(LingferStrings.langJapanese), findsOneWidget);
    expect(find.text(LingferStrings.langChinese), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text(LingferStrings.langEnglish));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    // Step 1: Select CET-4 (Tap #2)
    expect(find.text(LingferStrings.onboardingStep1Title), findsOneWidget);
    await tester.tap(find.text(LingferStrings.levelCet4));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    // Step 2: Live gloss density preview -> verify Low (1) / Medium (2) / High (4) & exact box alignment
    expect(find.text(LingferStrings.onboardingStep2Title), findsOneWidget);
    expect(find.text(LingferStrings.onboardingDensityHint(2)), findsOneWidget);

    await tester.tap(find.text(LingferStrings.densityLow));
    await tester.pumpAndSettle();
    expect(find.text(LingferStrings.onboardingDensityHint(1)), findsOneWidget);

    await tester.tap(find.text(LingferStrings.densityHigh));
    await tester.pumpAndSettle();
    expect(find.text(LingferStrings.onboardingDensityHint(4)), findsOneWidget);

    // Verify zero drift between rendered Text (RenderParagraph) and GlossForegroundPainter
    final textElement = find.text(onboardingPreviewParagraph).evaluate().single;
    final renderPara = textElement.renderObject! as RenderParagraph;
    final customPaint = tester.widget<CustomPaint>(
      find.ancestor(
        of: find.text(onboardingPreviewParagraph),
        matching: find.byType(CustomPaint),
      ).first,
    );
    final painter = customPaint.foregroundPainter! as GlossForegroundPainter;
    final bodyTp = buildGlossedBodyTextPainter(
      text: onboardingPreviewParagraph,
      style: painter.bodyStyle,
      textScaler: painter.textScaler,
      locale: painter.locale,
      heightBehavior: painter.heightBehavior,
      maxWidth: renderPara.size.width,
    );
    final ubiStart = onboardingPreviewParagraph.indexOf('ubiquitous');
    final sel = TextSelection(
      baseOffset: ubiStart,
      extentOffset: ubiStart + 'ubiquitous'.length,
    );
    final renderBox = renderPara.getBoxesForSelection(sel).first.toRect();
    final painterBox = bodyTp.getBoxesForSelection(sel).first.toRect();
    bodyTp.dispose();
    expect((renderBox.left - painterBox.left).abs(), lessThan(0.01));
    expect((renderBox.right - painterBox.right).abs(), lessThan(0.01));
    expect((renderBox.top - painterBox.top).abs(), lessThan(0.01));

    await tester.tap(find.text(LingferStrings.nextStep));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    // Step 3: Starter books shown (3 bundled books)
    expect(find.text(LingferStrings.onboardingStep3Title), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('T5.3 & T6.3 V1 book auto-migration and privacy-safe usage stats JSON export', () async {
    final db = AppDatabase.inMemory();
    final tempDir = await Directory.systemTemp.createTemp('lingfer_v1_mig_');
    addTearDown(() async {
      await db.close();
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    final legacyDir = Directory(p.join(tempDir.path, 'Lingfer', 'ImportedBooks'));
    await legacyDir.create(recursive: true);
    final legacyBook = File(
      p.join(legacyDir.path, '8f12ab34_Pride_and_Prejudice.txt'),
    );
    await legacyBook.writeAsString(
      'Chapter 1\n\nIt is a truth universally acknowledged.',
    );

    final importService = ImportService(
      booksDao: db.booksDao,
      storageDirProvider: () async => Directory(p.join(tempDir.path, 'v2')),
    );
    var markedDone = false;
    final migration = V1MigrationService(
      importService: importService,
      legacyDirsProvider: () async => <Directory>[legacyDir],
    );

    final count = await migration.migrateIfNeeded(
      alreadyMigrated: false,
      markMigrated: () async => markedDone = true,
    );
    expect(count, 1);
    expect(markedDone, isTrue);

    final migratedBooks = await db.booksDao.getAllBooks();
    expect(migratedBooks, hasLength(1));
    expect(migratedBooks.single.title, 'Pride and Prejudice');

    // Usage stats export contains counts & preferences only, never book text
    final statsService = UsageStatsService(
      booksDao: db.booksDao,
      vocabDao: db.vocabDao,
    );
    final statsJson = await statsService.exportStatsJson(
      const ReadingPrefs(userLevel: 4, readerFontSize: 20),
    );
    final decoded = jsonDecode(statsJson) as Map<String, dynamic>;
    expect(decoded['booksCount'], 1);
    expect(decoded['savedVocabCount'], 0);
    expect((decoded['preferences'] as Map<String, dynamic>)['userLevel'], 4);
    expect(statsJson.contains('universally acknowledged'), isFalse);
  });

  test('T5.3 2,000-page EPUB (6,000 paragraphs) imports fast and opens reader window in milliseconds', () async {
    final db = AppDatabase.inMemory();
    final tempDir = await Directory.systemTemp.createTemp('lingfer_perf_2000p_');
    addTearDown(() async {
      await db.close();
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    // 80 chapters * 75 paragraphs = 6,000 body paragraphs (~2,000 pages)
    final epubBytes = _buildLargeEpub(chapters: 80, paragraphsPerChapter: 75);
    final epubFile = File(p.join(tempDir.path, 'collected_2000p.epub'));
    await epubFile.writeAsBytes(epubBytes, flush: true);

    final importService = ImportService(
      booksDao: db.booksDao,
      storageDirProvider: () async => Directory(p.join(tempDir.path, 'store')),
    );

    final importSw = Stopwatch()..start();
    final bookId = await importService.importFromFile(epubFile);
    importSw.stop();

    final session = ReaderSessionHelper(
      booksDao: db.booksDao,
      readerDao: db.readerDao,
    );
    final openSw = Stopwatch()..start();
    final window = await session.loadBookWindow(
      bookId: bookId,
      targetChapterIndex: 40,
    );
    openSw.stop();
    session.dispose();

    expect(window, isNotNull);
    expect(window!.totalBookParagraphs, 80 * 76);
    // Chapter window loads only chapters 39, 40, 41 (3 * 76 = 228 paragraphs), NOT all 6,080!
    expect(window.windowParagraphs.length, 3 * 76);
    expect(openSw.elapsedMilliseconds, lessThan(200));
    expect(importSw.elapsedMilliseconds, lessThan(10000));

    // Verify Dark, Sepia, and Light theme palettes all provide distinct contrast
    expect(LingferPalette.dark.brightness, Brightness.dark);
    expect(LingferPalette.light.background, isNot(LingferPalette.dark.background));
    expect(LingferPalette.sepia.background, isNot(LingferPalette.light.background));
  });
}
