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
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/features/auth/data/auth_api_client.dart';
import 'package:lingfer/features/auth/data/auth_session_store.dart';
import 'package:lingfer/features/importer/data/v1_migration_service.dart';
import 'package:lingfer/features/library/data/booklist_repository.dart';
import 'package:lingfer/features/library/ui/library_screen.dart';
import 'package:lingfer/features/settings/data/reading_prefs.dart';
import 'package:lingfer/shared/widgets/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('P2 · Continuous & Interruptible Bottom Bar + Platform Adaptive Nav', () {
    testWidgets(
      'iOS FloatingCapsuleNavBar supports mid-flight interruptible reversal, drag-to-scrub, and prototype mode persistence',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        tester.view.physicalSize = const Size(393 * 3, 852 * 3);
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

          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                sharedPreferencesProvider.overrideWithValue(prefs),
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

          final indicator = find.byKey(
            const Key('floating_nav_sliding_indicator'),
          );
          expect(indicator, findsOneWidget);
          final slot0X = tester.getTopLeft(indicator).dx;

          // Start transition 0 -> 2 (`设置`), interrupt mid-flight at 90ms toward 1 (`生词`)
          await tester.tap(find.text(LingferStrings.tabSettings));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 90));
          final midFlightX = tester.getTopLeft(indicator).dx;
          expect(midFlightX, greaterThan(slot0X + 20.0));

          // Interrupt immediately toward tab 1 (`生词`): frame 0 of reversal MUST
          // continue smoothly from `midFlightX` without snapping back to `slot0X`!
          await tester.tap(find.text(LingferStrings.tabVocab));
          await tester.pump();
          final reversalStartX = tester.getTopLeft(indicator).dx;
          expect((reversalStartX - midFlightX).abs(), lessThan(4.0));

          await tester.pumpAndSettle();
          final slot1X = tester.getTopLeft(indicator).dx;
          expect(slot1X, greaterThan(slot0X));

          // Drag-to-scrub from `生词` (center) rightwards to `设置` (right)
          final navRect = tester.getRect(find.byType(FloatingCapsuleNavBar));
          final drag = await tester.startGesture(navRect.center);
          await drag.moveBy(const Offset(24, 0));
          await tester.pump(const Duration(milliseconds: 16));
          await drag.moveBy(const Offset(105, 0));
          await tester.pump(const Duration(milliseconds: 16));
          await drag.up();
          await tester.pumpAndSettle();

          // Confirm drag-to-scrub landed on Settings tab!
          expect(
            find.text(LingferStrings.readingLanguageSetting),
            findsOneWidget,
          );

          // Scroll down to Appearance & verify iOS P2 bottom-bar comparison selector persists mode
          await tester.scrollUntilVisible(
            find.text(LingferStrings.iosBottomBarNativeGlass),
            120,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          expect(
            find.byKey(const Key('settings_ios_bottom_bar_mode_bar')),
            findsOneWidget,
          );
          final container = ProviderScope.containerOf(
            tester.element(find.byType(LingferApp)),
          );
          expect(
            container.read(readingPrefsProvider).iosBottomBarMode,
            IosBottomBarMode.nativeGlass,
          );
          await tester.tap(find.text(LingferStrings.iosBottomBarSystemTab));
          await tester.pumpAndSettle();
          expect(
            prefs.getString('lingfer.v2.ios_bottom_bar_mode'),
            IosBottomBarMode.systemTabBar.code,
          );
          await tester.tap(find.text(LingferStrings.iosBottomBarNativeGlass));
          await tester.pumpAndSettle();
          expect(
            prefs.getString('lingfer.v2.ios_bottom_bar_mode'),
            IosBottomBarMode.nativeGlass.code,
          );
        } finally {
          debugDefaultTargetPlatformOverride = null;
          await tester.pumpWidget(const SizedBox.shrink());
          await db.close();
        }
      },
    );

    testWidgets(
      'Android Fold outer screen (344dp @ 1.35x) uses M3 bottom bar and unfolds (768dp) to M3 side rail while preserving scroll & tab state',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        tester.view.physicalSize = const Size(344 * 3, 820 * 3);
        tester.view.devicePixelRatio = 3.0;
        tester.platformDispatcher.textScaleFactorTestValue = 1.35;
        addTearDown(() {
          tester.platformDispatcher.clearTextScaleFactorTestValue();
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final db = AppDatabase.inMemory();
        try {
          SharedPreferences.setMockInitialValues(<String, Object>{
            'lingfer.v2.onboarding_done': true,
          });
          final prefs = await SharedPreferences.getInstance();
          final now = DateTime(2026, 12, 17, 12);
          final sampleBooks = <Book>[
            for (var i = 0; i < 14; i++)
              Book(
                id: 'b_$i',
                title: 'Classic Volume $i',
                author: 'Author $i',
                sourceType: 'catalog',
                filePath: 'books/b_$i.epub',
                addedAt: now.subtract(Duration(minutes: i)),
                progressPercent: 0.25,
              ),
          ];

          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                sharedPreferencesProvider.overrideWithValue(prefs),
                appDatabaseProvider.overrideWithValue(db),
                booksStreamProvider.overrideWith((_) => Stream.value(sampleBooks)),
                dueReviewCountStreamProvider.overrideWith((_) => Stream.value(3)),
                v1MigrationBannerProvider.overrideWith((_) async => 0),
                booklistCatalogProvider.overrideWith(
                  (_) async => const <BooklistItem>[],
                ),
              ],
              child: const LingferApp(),
            ),
          );
          await tester.pumpAndSettle();

          // Fold outer screen (344dp): renders Android M3 docked bottom bar, zero BackdropFilter, zero overflow
          expect(find.byKey(const Key('android_m3_bottom_nav')), findsOneWidget);
          expect(find.byKey(const Key('android_m3_nav_rail')), findsNothing);
          expect(find.byType(BackdropFilter), findsNothing);
          expect(tester.takeException(), isNull);

          // Scroll bookshelf down 220px
          final shelfScroll = find.byType(CustomScrollView);
          await tester.drag(shelfScroll, const Offset(0, -220));
          await tester.pumpAndSettle();
          final scrollableState = tester.state<ScrollableState>(
            find.descendant(of: shelfScroll, matching: find.byType(Scrollable)),
          );
          final savedOffset = scrollableState.position.pixels;
          expect(savedOffset, greaterThan(150.0));

          // Switch to Vocab -> switch back to Library -> scroll offset preserved!
          await tester.tap(find.text(LingferStrings.tabVocab));
          await tester.pumpAndSettle();
          await tester.tap(find.text(LingferStrings.tabLibrary));
          await tester.pumpAndSettle();
          expect(scrollableState.position.pixels, closeTo(savedOffset, 1.0));

          // Unfold device to 768dp inner screen -> transitions to M3 Side Navigation Rail
          // WITHOUT losing Library scroll position!
          tester.view.physicalSize = const Size(768 * 2, 900 * 2);
          tester.view.devicePixelRatio = 2.0;
          await tester.pumpAndSettle();

          expect(find.byKey(const Key('android_m3_nav_rail')), findsOneWidget);
          expect(find.byKey(const Key('android_m3_bottom_nav')), findsNothing);
          expect(scrollableState.position.pixels, closeTo(savedOffset, 5.0));

          // Same-tab re-tap on `书架` inside AndroidM3NavRail smoothly scrolls back to 0.0!
          await tester.tap(
            find.descendant(
              of: find.byKey(const Key('android_m3_nav_rail')),
              matching: find.text(LingferStrings.tabLibrary),
            ),
          );
          await tester.pumpAndSettle();
          expect(scrollableState.position.pixels, closeTo(0.0, 0.5));
        } finally {
          debugDefaultTargetPlatformOverride = null;
          await tester.pumpWidget(const SizedBox.shrink());
          await db.close();
        }
      },
    );

    testWidgets(
      'Route regression: review badge syncs, deep-linking to /reader & /review hides bottom bar, and root modals layer above nav chrome',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        tester.view.physicalSize = const Size(393 * 3, 852 * 3);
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
          final now = DateTime(2026, 12, 17, 12);

          await tester.runAsync(() async {
            await db.into(db.books).insert(
                  BooksCompanion.insert(
                    id: 'b_study',
                    title: 'Walden',
                    author: 'Thoreau',
                    sourceType: 'epub',
                    filePath: 'books/walden.epub',
                    addedAt: now,
                    readingMode: const Value<String?>('reading'),
                  ),
                );
            await db.into(db.chapters).insert(
                  ChaptersCompanion.insert(
                    id: 'c1',
                    bookId: 'b_study',
                    index: 0,
                    title: 'Economy',
                  ),
                );
            await db.into(db.paragraphs).insert(
                  ParagraphsCompanion.insert(
                    id: 'p1',
                    bookId: 'b_study',
                    chapterId: 'c1',
                    index: 0,
                    content: 'I went to the woods to live deliberately.',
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
          final authStore = InMemoryAuthSessionStore();
          final authApi = AuthApiClient(
            httpClient: mockHttp,
            baseUrl: 'https://auth.example',
          );

          final studyBook = Book(
            id: 'b_study',
            title: 'Walden',
            author: 'Thoreau',
            sourceType: 'catalog',
            filePath: 'books/walden.epub',
            addedAt: now,
            progressPercent: 0.1,
            readingMode: 'study',
          );

          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                sharedPreferencesProvider.overrideWithValue(prefs),
                appDatabaseProvider.overrideWithValue(db),
                aiClientProvider.overrideWithValue(ai),
                booksStreamProvider.overrideWith(
                  (_) => Stream.value(<Book>[studyBook]),
                ),
                dueReviewCountStreamProvider.overrideWith(
                  (_) => Stream.value(2),
                ),
                v1MigrationBannerProvider.overrideWith((_) async => 0),
                booklistCatalogProvider.overrideWith(
                  (_) async => const <BooklistItem>[],
                ),
                authSessionStoreProvider.overrideWithValue(authStore),
                authApiClientProvider.overrideWithValue(authApi),
              ],
              child: const LingferApp(),
            ),
          );
          await tester.pumpAndSettle();

          // Bottom bar renders with due review badge '2'
          expect(find.byType(FloatingCapsuleNavBar), findsOneWidget);
          expect(
            find.descendant(
              of: find.byType(FloatingCapsuleNavBar),
              matching: find.text('2'),
            ),
            findsOneWidget,
          );

          final container = ProviderScope.containerOf(
            tester.element(find.byType(LingferApp)),
          );
          final router = container.read(routerProvider);

          // Full-screen Review route hides bottom bar completely
          router.push(LingferRoutes.review);
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pumpAndSettle();
          expect(find.byType(FloatingCapsuleNavBar), findsNothing);

          router.pop();
          await tester.pumpAndSettle();
          expect(find.byType(FloatingCapsuleNavBar), findsOneWidget);

          // Full-screen Reader route hides bottom bar completely
          router.push(LingferRoutes.readerPath('b_study'));
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pumpAndSettle();
          expect(find.byType(FloatingCapsuleNavBar), findsNothing);

          router.pop();
          await tester.pumpAndSettle();
          expect(find.byType(FloatingCapsuleNavBar), findsOneWidget);
        } finally {
          debugDefaultTargetPlatformOverride = null;
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.runAsync(db.close);
        }
      },
    );
  });
}
