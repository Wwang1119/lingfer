import 'dart:math' as math;

import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingfer/app/app.dart';
import 'package:lingfer/app/router.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/features/importer/data/v1_migration_service.dart';
import 'package:lingfer/features/importer/domain/pdf_page_layout.dart';
import 'package:lingfer/features/library/data/booklist_repository.dart';
import 'package:lingfer/features/library/ui/library_screen.dart';
import 'package:lingfer/features/reader/domain/pdf_continuous_zoom_controller.dart';
import 'package:lingfer/features/reader/ui/glossed_paragraph_text.dart';
import 'package:lingfer/features/reader/ui/pdf_pure_marks_painter.dart';
import 'package:lingfer/features/reader/ui/reader_screen.dart';
import 'package:lingfer/features/reader/ui/selection_floating_capsule.dart';
import 'package:shared_preferences/shared_preferences.dart';

double _relativeLuminance(Color c) {
  double chan(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * chan(c.r) + 0.7152 * chan(c.g) + 0.0722 * chan(c.b);
}

double _wcagContrast(Color fg, Color bg) {
  final l1 = _relativeLuminance(fg);
  final l2 = _relativeLuminance(bg);
  final bright = math.max(l1, l2);
  final dark = math.min(l1, l2);
  return (bright + 0.05) / (dark + 0.05);
}

void main() {
  group('P3 · 阅读时让工具退到内容之后', () {
    testWidgets(
      'Hidden toolbar mounts zero BackdropFilter layers, summoning/theme-switching keeps body text rect 100% stationary, and landscape Dynamic Island safe areas are respected',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        tester.view.physicalSize = const Size(852 * 3, 393 * 3);
        tester.view.devicePixelRatio = 3.0;
        tester.view.viewPadding = const FakeViewPadding(
          left: 59 * 3,
          right: 59 * 3,
          bottom: 21 * 3,
        );
        tester.view.padding = const FakeViewPadding(
          left: 59 * 3,
          right: 59 * 3,
          bottom: 21 * 3,
        );
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          tester.view.resetViewPadding();
          tester.view.resetPadding();
        });

        final db = AppDatabase.inMemory();
        try {
          SharedPreferences.setMockInitialValues(<String, Object>{
            'lingfer.v2.onboarding_done': true,
          });
          final prefs = await SharedPreferences.getInstance();
          final now = DateTime(2026, 12, 17, 15);
          await tester.runAsync(() async {
            await db.into(db.books).insert(
                  BooksCompanion.insert(
                    id: 'b_p3',
                    title: 'Walden',
                    author: 'Henry David Thoreau',
                    sourceType: 'catalog',
                    filePath: 'books/walden.epub',
                    addedAt: now,
                    progressPercent: const Value<double>(0.42),
                    readingMode: const Value<String?>('study'),
                  ),
                );
            await db.into(db.chapters).insert(
                  ChaptersCompanion.insert(
                    id: 'c_p3',
                    bookId: 'b_p3',
                    index: 0,
                    title: 'Economy',
                  ),
                );
            await db.into(db.paragraphs).insert(
                  ParagraphsCompanion.insert(
                    id: 'p_p3_0',
                    bookId: 'b_p3',
                    chapterId: 'c_p3',
                    index: 0,
                    content:
                        'I went to the woods because I wished to live deliberately and front only the essential facts of life.',
                  ),
                );
          });

          final mockHttp = MockClient((_) async => http.Response('{}', 200));
          final ai = AiClient(
            vocabDao: db.vocabDao,
            httpClient: mockHttp,
            proxyUrl: '',
            appSecret: '',
            fixedInstallId: '550e8400-e29b-41d4-a716-446655440000',
          );

          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                sharedPreferencesProvider.overrideWithValue(prefs),
                appDatabaseProvider.overrideWithValue(db),
                aiClientProvider.overrideWithValue(ai),
                v1MigrationBannerProvider.overrideWith((_) async => 0),
                booklistCatalogProvider.overrideWith(
                  (_) async => const <BooklistItem>[],
                ),
              ],
              child: const LingferApp(),
            ),
          );
          await tester.pumpAndSettle();

          final container = ProviderScope.containerOf(
            tester.element(find.byType(LingferApp)),
          );
          container.read(routerProvider).push(LingferRoutes.readerPath('b_p3'));
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pumpAndSettle();

          expect(find.byType(ReaderScreen), findsOneWidget);

          // 1) Hidden state: ZERO BackdropFilter layers & ZERO toolbar buttons mounted!
          expect(find.byType(BackdropFilter), findsNothing);
          expect(
            find.byKey(const Key('reader_top_toolbar_surface')),
            findsNothing,
          );

          final paraFinder = find.byType(GlossedParagraphText).first;
          final paraRectBefore = tester.getRect(paraFinder);
          expect(paraRectBefore.left, greaterThanOrEqualTo(59.0));
          expect(paraRectBefore.right, lessThanOrEqualTo(852.0 - 59.0));

          // 2) Tap empty landscape side margin (x=72, outside 640pt column) -> summons toolbar!
          await tester.tapAt(const Offset(72, 200));
          await tester.pumpAndSettle();

          expect(
            find.byKey(const Key('reader_top_toolbar_surface')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('reader_bottom_toolbar_surface')),
            findsOneWidget,
          );
          expect(find.byType(BackdropFilter), findsNWidgets(2));

          // Body paragraph stayed 100% stationary (zero layout shift)!
          expect(tester.getRect(paraFinder), equals(paraRectBefore));

          // Landscape Dynamic Island safe area respected by toolbar buttons
          final backRect = tester.getRect(
            find.byKey(const Key('reader_toolbar_back_button')),
          );
          final tocRect = tester.getRect(
            find.byKey(const Key('reader_toolbar_toc_button')),
          );
          final aaRect = tester.getRect(
            find.byKey(const Key('reader_toolbar_typography_button')),
          );
          expect(backRect.left, greaterThanOrEqualTo(59.0));
          expect(tocRect.right, lessThanOrEqualTo(852.0 - 59.0));
          expect(aaRect.bottom, lessThanOrEqualTo(393.0 - 21.0));

          // 3) Switch theme Light -> Sepia -> Dark via `Aa` sheet -> body text rect stays stationary!
          await tester.tap(
            find.byKey(const Key('reader_toolbar_typography_button')),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text(LingferStrings.themeDark));
          await tester.pumpAndSettle();
          expect(container.read(themeKindProvider), LingferThemeKind.dark);

          // Dismiss `Aa` sheet by tapping top barrier
          await tester.tapAt(const Offset(426, 20));
          await tester.pumpAndSettle();
          expect(tester.getRect(paraFinder), equals(paraRectBefore));

          // 4) Close transition via `<` back button returns cleanly to Bookshelf
          await tester.tap(find.byKey(const Key('reader_toolbar_back_button')));
          await tester.pumpAndSettle();
          expect(find.byType(ReaderScreen), findsNothing);
        } finally {
          debugDefaultTargetPlatformOverride = null;
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.runAsync(db.close);
        }
      },
    );

    testWidgets(
      'Android preserves long-press text selection + System Back (clears selection first without closing book) and auto-recedes toolbar on selection',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        tester.view.physicalSize = const Size(412 * 3, 915 * 3);
        tester.view.devicePixelRatio = 3.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final db = AppDatabase.inMemory();
        try {
          SharedPreferences.setMockInitialValues(<String, Object>{
            'lingfer.v2.onboarding_done': true,
          });
          final prefs = await SharedPreferences.getInstance();
          final now = DateTime(2026, 12, 17, 15);
          final book = Book(
            id: 'b_and',
            title: 'On Liberty',
            author: 'J. S. Mill',
            sourceType: 'epub',
            filePath: 'books/liberty.epub',
            addedAt: now,
            progressPercent: 0.2,
            readingMode: 'reading',
          );
          await tester.runAsync(() async {
            await db.into(db.books).insert(book);
            await db.into(db.chapters).insert(
                  ChaptersCompanion.insert(
                    id: 'c_and',
                    bookId: 'b_and',
                    index: 0,
                    title: 'Introductory',
                  ),
                );
            await db.into(db.paragraphs).insert(
                  ParagraphsCompanion.insert(
                    id: 'p_and_0',
                    bookId: 'b_and',
                    chapterId: 'c_and',
                    index: 0,
                    content:
                        'The struggle between Liberty and Authority is the most conspicuous feature in the portions of history with which we are earliest familiar, particularly in Greece, Rome, and England.',
                  ),
                );
          });

          final mockHttp = MockClient((_) async => http.Response('{}', 200));
          final ai = AiClient(
            vocabDao: db.vocabDao,
            httpClient: mockHttp,
            proxyUrl: '',
            appSecret: '',
            fixedInstallId: '550e8400-e29b-41d4-a716-446655440000',
          );

          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                sharedPreferencesProvider.overrideWithValue(prefs),
                appDatabaseProvider.overrideWithValue(db),
                aiClientProvider.overrideWithValue(ai),
                booksStreamProvider.overrideWith((_) => Stream.value(<Book>[book])),
                v1MigrationBannerProvider.overrideWith((_) async => 0),
                booklistCatalogProvider.overrideWith(
                  (_) async => const <BooklistItem>[],
                ),
              ],
              child: const LingferApp(),
            ),
          );
          await tester.pumpAndSettle();

          final container = ProviderScope.containerOf(
            tester.element(find.byType(LingferApp)),
          );
          container.read(routerProvider).push(LingferRoutes.readerPath('b_and'));
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pumpAndSettle();

          // Summon reader toolbar by tapping empty bottom area below paragraph
          await tester.tapAt(const Offset(200, 600));
          await tester.pumpAndSettle();
          expect(
            find.byKey(const Key('reader_top_toolbar_surface')),
            findsOneWidget,
          );

          // Long-press on line 3 of paragraph text (well below the 56pt top toolbar)
          // -> toolbar auto-recedes, SelectionFloatingCapsule appears without conflict!
          final paraRect =
              tester.getRect(find.byType(GlossedParagraphText).first);
          await tester.longPressAt(Offset(paraRect.left + 64, paraRect.bottom - 14));
          await tester.pumpAndSettle();

          expect(find.byType(SelectionFloatingCapsule), findsOneWidget);
          expect(
            find.byKey(const Key('reader_top_toolbar_surface')),
            findsNothing,
          );

          // 1st Android System Back: clears selection & stays in ReaderScreen!
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(find.byType(SelectionFloatingCapsule), findsNothing);
          expect(find.byType(ReaderScreen), findsOneWidget);

          // 2nd Android System Back: pops ReaderScreen back to LibraryScreen!
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(find.byType(ReaderScreen), findsNothing);
          expect(find.byType(LibraryScreen), findsOneWidget);
        } finally {
          debugDefaultTargetPlatformOverride = null;
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.runAsync(db.close);
        }
      },
    );

    test(
      'Dark-mode WCAG AAA/AA text contrast & PDF Portrait <-> Landscape rotation re-anchoring',
      () {
        const dark = LingferPalette.dark;
        expect(
          _wcagContrast(dark.ink, dark.background),
          greaterThan(12.0),
        );
        expect(
          _wcagContrast(dark.gloss, dark.background),
          greaterThan(7.0),
        );
        expect(
          _wcagContrast(LingferTokens.readerTranslationInk(dark), dark.surface),
          greaterThan(9.5),
        );
        // PDF paper canvas always uses high-contrast Light ink on #FFFFFF paper
        expect(
          _wcagContrast(LingferPalette.light.brand, LingferTokens.pdfPaperCanvas),
          greaterThan(12.0),
        );
        expect(
          _wcagContrast(LingferPalette.light.gloss, LingferTokens.pdfPaperCanvas),
          greaterThan(5.0),
        );

        // Verify PdfContinuousZoomController Portrait (393x800) <-> Landscape (734x372) re-anchoring
        final zoom = PdfContinuousZoomController();
        final dims = List<PdfPageDimension>.filled(
          10,
          const PdfPageDimension(width: 612, height: 792),
        );
        expect(
          zoom.ensureBaseGeometry(viewW: 393, viewH: 800, dims: dims),
          isTrue,
        );
        // Scroll 40% down Page 6 in Portrait
        final portraitOffset =
            zoom.pageTopOffset(6) + 0.4 * zoom.baseHeights[6];
        final frac = zoom.capturePageAnchorFraction(6, portraitOffset);
        expect(frac, closeTo(0.4, 0.001));

        // Rotate to Landscape -> ensureBaseGeometry updates page heights and re-anchors cleanly to Page 6 @ 40%
        expect(
          zoom.ensureBaseGeometry(viewW: 734, viewH: 372, dims: dims),
          isTrue,
        );
        final landscapeOffset = zoom.reanchoredOffsetForPage(6, frac);
        expect(
          zoom.binarySearchPage(landscapeOffset + 10),
          equals(6),
        );
        expect(
          zoom.capturePageAnchorFraction(6, landscapeOffset),
          closeTo(0.4, 0.005),
        );
      },
    );

    testWidgets(
      'PdfPagePaperCanvas keeps high-contrast paper ink for handles and underlines even when Dark theme is active',
      (tester) async {
        final onePxPng = Uint8List.fromList(<int>[
          0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
          0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
          0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
          0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
          0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
          0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
        ]);
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: PdfPagePaperCanvas(
              pngBytes: onePxPng,
              layout: null,
              overlays: const [],
              selectedWordIndex: null,
              rangeStart: null,
              rangeEnd: null,
              marqueeNorm: null,
              palette: LingferPalette.dark,
            ),
          ),
        );
        final paint = tester.widget<CustomPaint>(find.byType(CustomPaint));
        final painter = paint.foregroundPainter! as PdfPureMarksPainter;
        expect(painter.brandColor, LingferPalette.light.brand);
        expect(painter.glossColor, LingferPalette.light.gloss);
      },
    );
  });
}
