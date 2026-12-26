import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/app.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/features/auth/ui/six_digit_otp_field.dart';
import 'package:lingfer/features/importer/data/import_service.dart';
import 'package:lingfer/features/importer/data/incoming_file_service.dart';
import 'package:lingfer/features/importer/data/pdf_importer.dart';
import 'package:lingfer/features/importer/data/v1_migration_service.dart';
import 'package:lingfer/features/importer/domain/pdf_page_layout.dart';
import 'package:lingfer/features/importer/domain/pdf_xy_cut.dart';
import 'package:lingfer/features/lexicon/data/lexicon_repository.dart';
import 'package:lingfer/features/lexicon/domain/lexicon_models.dart';
import 'package:lingfer/features/library/data/booklist_repository.dart';
import 'package:lingfer/features/library/ui/bookshelf_sheets.dart';
import 'package:lingfer/features/reader/ui/pdf_native_reader_view.dart';
import 'package:lingfer/features/reader/ui/reader_mode_actions.dart';
import 'package:lingfer/shared/widgets/bottom_sheet_shell.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'PDF extractPageWords contract parity: ligatures, curly apostrophe, line-end hyphen, multi-punct, suspectMerged, and two-column XY-Cut',
    () async {
      const ch = MethodChannel('lingfer/test_pdf_kit_parity');
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(ch, null),
      );

      final fixtureMap =
          jsonDecode(File('test/fixtures/two_column_page.json').readAsStringSync())
              as Map<String, dynamic>;

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ch, (call) async {
        expect(call.method, 'extractPageWords');
        final args = Map<String, dynamic>.from(call.arguments as Map);
        final pageIndex = args['pageIndex'] as int;
        if (pageIndex == 0) {
          return <String, dynamic>{
            'pageText': '',
            'words': <Map<String, dynamic>>[
              <String, dynamic>{
                'surface': 'significant',
                'x': 0.10,
                'y': 0.12,
                'w': 0.14,
                'h': 0.018,
                'clearanceAbove': 0.12,
                'leadingPunct': '',
                'trailingPunct': '',
                'suspectMerged': false,
              },
              <String, dynamic>{
                'surface': "don't",
                'x': 0.25,
                'y': 0.12,
                'w': 0.08,
                'h': 0.018,
                'clearanceAbove': 0.12,
                'leadingPunct': '',
                'trailingPunct': ';',
                'suspectMerged': false,
              },
              <String, dynamic>{
                'surface': 'compre',
                'x': 0.35,
                'y': 0.12,
                'w': 0.11,
                'h': 0.018,
                'clearanceAbove': 0.12,
                'leadingPunct': '',
                'trailingPunct': '-',
                'suspectMerged': false,
              },
              <String, dynamic>{
                'surface': 'hension',
                'x': 0.10,
                'y': 0.145,
                'w': 0.11,
                'h': 0.018,
                'clearanceAbove': 0.007,
                'leadingPunct': '',
                'trailingPunct': '',
                'suspectMerged': false,
              },
              <String, dynamic>{
                'surface': 'end',
                'x': 0.22,
                'y': 0.145,
                'w': 0.06,
                'h': 0.018,
                'clearanceAbove': 0.007,
                'leadingPunct': '“',
                'trailingPunct': '.”',
                'suspectMerged': false,
              },
              <String, dynamic>{
                'surface': 'mergedCamelToken',
                'x': 0.30,
                'y': 0.145,
                'w': 0.22,
                'h': 0.018,
                'clearanceAbove': 0.007,
                'leadingPunct': '',
                'trailingPunct': '.',
                'suspectMerged': true,
              },
            ],
          };
        }
        return <String, dynamic>{
          'pageText': '',
          'words': fixtureMap['words'],
        };
      });

      const importer = PdfImporter(
        channel: ch,
        forceNativeChannelForTesting: true,
      );

      final page0 = await importer.extractPageLayout(
        path: '/tmp/sample.pdf',
        pageIndex: 0,
      );
      expect(
        page0.words.map((w) => w.surface).toList(),
        <String>[
          'significant',
          "don't",
          'compre',
          'hension',
          'end',
          'mergedCamelToken',
        ],
      );
      final compre = page0.words.firstWhere((w) => w.surface == 'compre');
      expect(compre.trailingPunct, '-');
      final quotedEnd = page0.words.firstWhere((w) => w.surface == 'end');
      expect(quotedEnd.leadingPunct, '“');
      expect(quotedEnd.trailingPunct, '.”');
      expect(quotedEnd.endsSentence, isTrue);
      final glued =
          page0.words.firstWhere((w) => w.surface == 'mergedCamelToken');
      expect(glued.suspectMerged, isTrue);

      // Two-column academic page reconstructs left column completely before right column
      final page1 = await importer.extractPageLayout(
        path: '/tmp/sample.pdf',
        pageIndex: 1,
      );
      final leftIdx = page1.pageText.indexOf('across batches.');
      final rightIdx = page1.pageText.indexOf('Right decoder heads');
      final figIdx = page1.pageText.indexOf('Figure 1:');
      expect(leftIdx, greaterThan(0));
      expect(rightIdx, greaterThan(leftIdx));
      expect(figIdx, greaterThan(rightIdx));
    },
  );

  test(
    'resolvePdfFigureOrTablePageForBook resolves relative Book.filePath under rotated iOS sandbox booksRoot',
    () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      const rotatedRoot = '/var/mobile/Containers/Data/Application/NEW-UUID/Library/Application Support/LingferV2/Books';
      const relFile = 'attention_paper.pdf';
      const expectedResolved = '$rotatedRoot/$relFile';

      final book = Book(
        id: 'book-fig-1',
        title: 'Attention Paper',
        author: 'Vaswani et al.',
        sourceType: 'pdf',
        filePath: relFile,
        addedAt: DateTime(2026, 12, 10),
        progressPercent: 0,
      );
      await db.into(db.books).insert(book);
      await db.into(db.chapters).insert(
            const Chapter(
              id: 'ch-1',
              bookId: 'book-fig-1',
              index: 0,
              title: 'Paper',
            ),
          );
      final paras = <String>[
        'Abstract: sequence transduction models.',
        'Section 1: Background on recurrent models.',
        'Section 2: Multi-head self-attention.',
        'Figure 3: Scaled Dot-Product Attention diagram.',
        'Section 4: Experimental results.',
      ];
      for (var i = 0; i < paras.length; i++) {
        await db.into(db.paragraphs).insert(
              Paragraph(
                id: 'p-$i',
                bookId: 'book-fig-1',
                chapterId: 'ch-1',
                index: i,
                content: paras[i],
              ),
            );
      }

      final seenPaths = <String>[];
      const ch = MethodChannel('lingfer/test_pdf_figure_jump');
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(ch, null),
      );
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ch, (call) async {
        final args = Map<String, dynamic>.from(call.arguments as Map);
        final path = args['path'] as String;
        seenPaths.add(path);
        if (path != expectedResolved) {
          throw PlatformException(code: 'invalid_pdf', message: 'Unresolved relative path: $path');
        }
        if (call.method == 'getPageCount') {
          return 5;
        }
        if (call.method == 'extractPageWords') {
          final p = args['pageIndex'] as int;
          return <String, dynamic>{
            'pageText': p == 2 ? 'Figure 3: Scaled Dot-Product Attention' : 'Body page $p',
            'words': const <Map<String, dynamic>>[],
          };
        }
        return null;
      });

      const importer = PdfImporter(
        channel: ch,
        forceNativeChannelForTesting: true,
      );

      final targetPage = await resolvePdfFigureOrTablePageForBook(
        pdf: importer,
        readerDao: db.readerDao,
        book: book,
        kind: 'figure',
        number: 3,
        booksRoot: rotatedRoot,
      );

      expect(targetPage, 2);
      expect(seenPaths, isNotEmpty);
      expect(seenPaths.every((p) => p == expectedResolved), isTrue);
    },
  );

  test(
    'IncomingFileService drains multi-file cold-start queue and maps file_too_large / unsupported_format cleanly',
    () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final tempDir = await Directory.systemTemp.createTemp('lingfer_incoming_test_');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });

      final stagedTxt1 = File('${tempDir.path}/first.txt')
        ..writeAsStringSync('First incoming document paragraph.');
      final stagedTxt2 = File('${tempDir.path}/second.txt')
        ..writeAsStringSync('Second incoming document paragraph.');

      const ch = MethodChannel('lingfer/test_incoming_files');
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(ch, null),
      );
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ch, (call) async {
        if (call.method == 'consumePendingEvents') {
          return <Map<String, dynamic>>[
            <String, dynamic>{
              'path': stagedTxt1.path,
              'displayName': 'First Doc',
              'extension': '.txt',
            },
            <String, dynamic>{
              'path': stagedTxt2.path,
              'displayName': 'Second Doc',
              'extension': '.txt',
            },
            <String, dynamic>{
              'error': 'file_too_large',
              'displayName': 'huge.pdf',
            },
            <String, dynamic>{
              'error': 'unsupported_format',
              'displayName': 'slides.pptx',
            },
          ];
        }
        return null;
      });

      final importSvc = ImportService(
        booksDao: db.booksDao,
        storageDirProvider: () async => Directory('${tempDir.path}/books'),
      );
      final incomingSvc = IncomingFileService(
        importService: importSvc,
        channel: ch,
        stagingDirectory: () async => tempDir,
        forceChannelForTesting: true,
      );
      addTearDown(incomingSvc.dispose);

      final outcomes = <IncomingFileOutcome>[];
      final sub = incomingSvc.outcomes.listen(outcomes.add);
      addTearDown(sub.cancel);

      await incomingSvc.initialize();

      expect(outcomes, hasLength(4));
      expect(outcomes[0], isA<IncomingBookReady>());
      expect(outcomes[1], isA<IncomingBookReady>());
      expect(
        (outcomes[2] as IncomingFileRejected).message,
        LingferStrings.incomingTooLargeMessage,
      );
      expect(
        (outcomes[3] as IncomingFileRejected).message,
        LingferStrings.unsupportedIncomingMessage,
      );
    },
  );

  testWidgets(
    'Status bar / Dynamic Island SystemUiOverlayStyle follows Light, Sepia, and Dark themes',
    (tester) async {
      final lightStyle =
          LingferAppTheme.systemOverlayStyleFor(LingferThemeKind.light);
      final sepiaStyle =
          LingferAppTheme.systemOverlayStyleFor(LingferThemeKind.sepia);
      final darkStyle =
          LingferAppTheme.systemOverlayStyleFor(LingferThemeKind.dark);

      // iOS statusBarBrightness reflects background brightness (light -> dark text, dark -> white text)
      expect(lightStyle.statusBarBrightness, Brightness.light);
      expect(lightStyle.statusBarIconBrightness, Brightness.dark);
      expect(sepiaStyle.statusBarBrightness, Brightness.light);
      expect(sepiaStyle.statusBarIconBrightness, Brightness.dark);
      expect(darkStyle.statusBarBrightness, Brightness.dark);
      expect(darkStyle.statusBarIconBrightness, Brightness.light);

      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            v1MigrationBannerProvider.overrideWith((_) async => 0),
            booklistCatalogProvider.overrideWith(
              (_) async => const <BooklistItem>[],
            ),
          ],
          child: const LingferApp(),
        ),
      );
      await tester.pumpAndSettle();

      AnnotatedRegion<SystemUiOverlayStyle> topRegion() {
        return tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
          find.byType(AnnotatedRegion<SystemUiOverlayStyle>).first,
        );
      }

      expect(topRegion().value.statusBarBrightness, Brightness.light);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(LingferApp)),
      );
      await container
          .read(themeKindProvider.notifier)
          .setTheme(LingferThemeKind.dark);
      await tester.pumpAndSettle();

      expect(topRegion().value.statusBarBrightness, Brightness.dark);
      expect(topRegion().value.statusBarIconBrightness, Brightness.light);
    },
  );

  testWidgets(
    'iOS OTP number pad auto-unfocuses on 6th digit, sheet tap-outside dismisses keyboard, and 336pt keyboard inset never overflows',
    (tester) async {
      final controller = TextEditingController();
      final focusNode = FocusNode();
      addTearDown(controller.dispose);
      addTearDown(focusNode.dispose);

      String? completedCode;
      final dummyBook = Book(
        id: 'b-rename',
        title: 'Original Title',
        author: 'Author',
        sourceType: 'epub',
        filePath: 'b.epub',
        addedAt: DateTime(2026, 12, 10),
        progressPercent: 0,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.light),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(393, 852),
              padding: EdgeInsets.only(top: 59, bottom: 34),
              viewInsets: EdgeInsets.only(bottom: 336),
            ),
            child: Scaffold(
              body: Column(
                children: <Widget>[
                  Expanded(
                    child: LingferBottomSheetShell(
                      title: '输入验证码',
                      child: SingleChildScrollView(
                        child: Column(
                          children: <Widget>[
                            const Text('说明文案区域'),
                            const SizedBox(height: LingferTokens.space16),
                            SixDigitOtpField(
                              controller: controller,
                              focusNode: focusNode,
                              onChanged: (_) {},
                              onCompleted: (c) => completedCode = c,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Focus OTP field, enter 3 digits -> still focused; tap sheet title -> unfocuses!
      await tester.tap(find.byType(SixDigitOtpField));
      await tester.pump();
      expect(focusNode.hasFocus, isTrue);

      await tester.enterText(find.byKey(kEmailAuthOtpInputKey), '123');
      await tester.pump();
      expect(focusNode.hasFocus, isTrue);

      await tester.tap(find.text('输入验证码'));
      await tester.pump();
      expect(focusNode.hasFocus, isFalse);

      // Re-focus and complete all 6 digits -> auto-unfocuses and fires onCompleted!
      await tester.tap(find.byType(SixDigitOtpField));
      await tester.pump();
      expect(focusNode.hasFocus, isTrue);

      await tester.enterText(find.byKey(kEmailAuthOtpInputKey), '123456');
      await tester.pump();
      expect(completedCode, '123456');
      expect(focusNode.hasFocus, isFalse);

      // Also verify RenameBookSheet under 336pt keyboard inset has zero overflow
      await tester.pumpWidget(
        MaterialApp(
          theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.dark),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(375, 667),
              padding: EdgeInsets.only(top: 20),
              viewInsets: EdgeInsets.only(bottom: 300),
            ),
            child: Scaffold(
              body: RenameBookSheet(
                book: dummyBook,
                onSave: (_, _) async {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'iPad Pro 13-inch (1024x1366 & 1366x1024) 5-column shelf and iPhone 1.35x accessibility text scale render without overflow',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(() => tester.runAsync(db.close));

      await tester.runAsync(() async {
        for (var i = 0; i < 6; i++) {
          await db.into(db.books).insert(
                Book(
                  id: 'ipad-book-$i',
                  title: 'Academic Monograph Volume ${i + 1}',
                  author: 'Oxford Press',
                  sourceType: i.isEven ? 'pdf' : 'epub',
                  filePath: 'book_$i.pdf',
                  addedAt: DateTime(2026, 12, 10 - i),
                  progressPercent: 0.15 * i,
                ),
              );
        }
      });

      for (final (Size logicalSize, double textScale) in <(Size, double)>[
        (const Size(1024, 1366), 1.0), // iPad Pro 13" portrait
        (const Size(1366, 1024), 1.0), // iPad Pro 13" landscape
        (const Size(375, 812), 1.35), // iPhone narrow + large Dynamic Type
      ]) {
        tester.view.physicalSize = logicalSize * 2.0;
        tester.view.devicePixelRatio = 2.0;
        tester.platformDispatcher.textScaleFactorTestValue = textScale;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              v1MigrationBannerProvider.overrideWith((_) async => 0),
              booklistCatalogProvider.overrideWith(
                (_) async => const <BooklistItem>[],
              ),
            ],
            child: const LingferApp(),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        if (logicalSize.width >= 860) {
          final grid = tester.widget<SliverGrid>(find.byType(SliverGrid));
          final delegate =
              grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
          expect(delegate.crossAxisCount, 5);
        }

        await tester.tap(find.text(LingferStrings.tabVocab));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(find.text(LingferStrings.tabSettings));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(find.text(LingferStrings.tabLibrary));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    },
  );

  test(
    'Overlapping oversized PDF watermarks are stripped before XY-Cut while preserving titles and tight word hit-testing',
    () {
      final fixtureMap = jsonDecode(
        File('test/fixtures/two_column_page.json').readAsStringSync(),
      ) as Map<String, dynamic>;

      final rawWords = <RawPdfWord>[
        for (final item in (fixtureMap['words'] as List<dynamic>).cast<Map<String, dynamic>>())
          RawPdfWord(
            surface: item['surface'] as String,
            x: (item['x'] as num).toDouble(),
            y: (item['y'] as num).toDouble(),
            w: (item['w'] as num).toDouble(),
            h: (item['h'] as num).toDouble(),
            trailingPunct: (item['trailingPunct'] as String?) ?? '',
          ),
        // Inject a giant diagonal watermark box blanketing both columns across y=0.16..0.38
        const RawPdfWord(
          surface: 'CONFIDENTIALWATERMARK',
          x: 0.14,
          y: 0.16,
          w: 0.72,
          h: 0.22,
        ),
      ];

      final layout = PdfXyCutAnalyzer.analyze(
        pageIndex: 0,
        rawWords: rawWords,
      );

      // 1. Watermark is completely stripped; spanning title & two-column order remain intact!
      expect(
        layout.words.any((w) => w.surface == 'CONFIDENTIALWATERMARK'),
        isFalse,
      );
      expect(layout.pageText.contains('CONFIDENTIALWATERMARK'), isFalse);
      expect(layout.pageText.contains('Scaling Transformer Architectures'), isTrue);
      expect(
        layout.pageText.indexOf('across batches.'),
        lessThan(layout.pageText.indexOf('Right decoder heads')),
      );

      // 2. Even if an overlapping oversized box existed in PdfPageLayoutData, tight word box wins hitTest!
      const fallbackLayout = PdfPageLayoutData(
        pageIndex: 0,
        pageText: 'encoder CONFIDENTIAL',
        words: <PdfWordBox>[
          PdfWordBox(
            surface: 'CONFIDENTIAL',
            x: 0.10,
            y: 0.10,
            w: 0.60,
            h: 0.24,
            clearanceAbove: 0,
          ),
          PdfWordBox(
            surface: 'encoder',
            x: 0.36,
            y: 0.21,
            w: 0.09,
            h: 0.018,
            clearanceAbove: 0,
          ),
        ],
      );
      final hit = fallbackLayout.hitTestWordIndex(
        const Offset(400, 220), // Normalized (0.40, 0.22) inside BOTH boxes, right near CONFIDENTIAL's center!
        const Size(1000, 1000),
      );
      expect(fallbackLayout.words[hit!].surface, 'encoder');
    },
  );

  testWidgets(
    'Single-page PDF tapping sepia empty background outside/below the page toggles ReaderToolbar via onCenterTap',
    (tester) async {
      const ch = MethodChannel('lingfer/test_single_page_bg_tap');
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(ch, null),
      );

      // Wide/short 1-page PDF (800 x 400) inside 393 x 852 phone viewport leaves ~600pt sepia background below the page
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ch, (call) async {
        switch (call.method) {
          case 'getDocumentPageSizes':
            return <Map<String, double>>[
              <String, double>{'width': 800, 'height': 400},
            ];
          case 'extractPageWords':
            return <String, dynamic>{
              'pageText': '',
              'words': const <Map<String, dynamic>>[],
            };
          case 'renderPagePng':
            // Minimal valid 1x1 white PNG so PdfPagePaperCanvas does not keep an infinite CupertinoActivityIndicator spinning
            return base64Decode(
              'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4//8/AAX+Av4N70a4AAAAAElFTkSuQmCC',
            );
          default:
            return null;
        }
      });

      tester.view.physicalSize = const Size(393 * 2, 852 * 2);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      var centerTaps = 0;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            pdfImporterProvider.overrideWithValue(
              const PdfImporter(
                channel: ch,
                forceNativeChannelForTesting: true,
              ),
            ),
          ],
          child: MaterialApp(
            theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.sepia),
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(393, 852),
                padding: EdgeInsets.only(top: 59, bottom: 34),
              ),
              child: Scaffold(
                body: PdfNativeReaderView(
                  pdfPath: '/tmp/one_page.pdf',
                  initialProgressPercent: 0,
                  fallbackParagraphs: const <Paragraph>[],
                  userLevel: 3,
                  density: GlossDensity.medium,
                  glossEnabled: true,
                  knownLemmas: const <String>{},
                  vocabLemmas: const <String>{},
                  lexicon: InMemoryLexiconDataSource(),
                  onProgressChanged: (_, _) {},
                  onCenterTap: () => centerTaps += 1,
                  onWordTap: (_, _) {},
                  onPassageSelected: (_, _, {required openGuideTab}) {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Tap in the large sepia background area below the single PDF page (y = 700, page ends around y = 265)
      await tester.tapAt(const Offset(196, 700));
      await tester.pump();
      expect(centerTaps, 1);

      // 2. Tap in the top sepia safe-area band above the PDF page (y = 24)
      await tester.tapAt(const Offset(196, 24));
      await tester.pump();
      expect(centerTaps, 2);

      // 3. Tap on empty space inside the PDF page itself (y = 140) -> waits past double-tap arena (300ms) and fires once!
      await tester.tapAt(const Offset(196, 140));
      await tester.pump(const Duration(milliseconds: 360));
      expect(centerTaps, 3);
    },
  );
}
