import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/app.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/features/importer/data/v1_migration_service.dart';
import 'package:lingfer/features/library/data/booklist_repository.dart';
import 'package:lingfer/features/library/ui/library_screen.dart';
import 'package:lingfer/features/reader/ui/glossed_paragraph_text.dart';
import 'package:lingfer/features/settings/data/reading_prefs.dart';
import 'package:lingfer/features/settings/ui/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/shell_fixture.dart';

Future<void> tap(WidgetTester tester, Finder target) async {
  await Scrollable.ensureVisible(tester.element(target), alignment: .4);
  await tester.pumpAndSettle();
  expect(target.hitTestable(), findsOneWidget);
  await tester.tap(target);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

Future<void> close(WidgetTester tester) async {
  debugDefaultTargetPlatformOverride = null;
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}

class _UnwritablePreferences extends Fake implements SharedPreferences {
  _UnwritablePreferences(this.throws);
  final bool throws;
  @override
  bool containsKey(String key) => false;
  @override
  Future<bool> setBool(String key, bool value) async {
    if (throws) throw StateError('preferences unavailable');
    return false;
  }

  @override
  String? getString(String key) => null;
  @override
  double? getDouble(String key) => null;
  @override
  int? getInt(String key) => null;
  @override
  bool? getBool(String key) => null;
}

void main() {
  for (final throws in [true, false]) {
    test(
      'completion stays session-local if the platform write fails ($throws)',
      () async {
        final scope = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(
              _UnwritablePreferences(throws),
            ),
          ],
        );
        addTearDown(scope.dispose);
        expect(scope.read(readingPrefsProvider).onboardingCompleted, isFalse);
        expect(
          await scope
              .read(readingPrefsProvider.notifier)
              .setOnboardingCompleted(true),
          isFalse,
        );
        expect(scope.read(readingPrefsProvider).onboardingCompleted, isTrue);
      },
    );
  }
  for (final (platform, size) in [
    (TargetPlatform.android, const Size(309, 640)),
    (TargetPlatform.iOS, const Size(740, 320)),
  ]) {
    testWidgets(
      '$platform at 200% can backtrack and exit without adding a book',
      (tester) async {
        try {
          await showShell(
            tester,
            platform: platform,
            size: size,
            scale: 2,
            theme: LingferThemeKind.dark,
            welcome: true,
          );
          await tap(tester, find.text(LingferStrings.langEnglish));
          await tap(tester, find.text(LingferWelcomeStrings.leisure));
          expect(find.byType(GlossedParagraphText), findsOneWidget);
          await tap(tester, find.text(LingferStrings.densityHigh));
          await tap(tester, find.text(LingferStrings.nextStep));
          expect(find.text(LingferWelcomeStrings.empty), findsOneWidget);
          if (platform == TargetPlatform.android) {
            await tester.binding.handlePopRoute();
            await tester.pumpAndSettle();
          } else {
            await tap(tester, find.byKey(const Key('onboarding_back')));
          }
          expect(find.byType(GlossedParagraphText), findsOneWidget);
          await tap(tester, find.byKey(const Key('onboarding_exit')));
          final container = ProviderScope.containerOf(
            tester.element(find.byType(LibraryScreen)),
          );
          final prefs = container.read(readingPrefsProvider);
          expect(prefs.onboardingCompleted, isTrue);
          expect(prefs.glossDensity.name, 'high');
          expect(
            await container.read(appDatabaseProvider).booksDao.getAllBooks(),
            isEmpty,
          );
          expect(
            await container
                .read(appDatabaseProvider)
                .vocabDao
                .getAllVocabWithSource(),
            isEmpty,
          );
        } finally {
          await close(tester);
        }
      },
    );
  }

  testWidgets(
    'skip persists on restart, replay from settings returns to settings',
    (tester) async {
      try {
        await showShell(
          tester,
          platform: TargetPlatform.iOS,
          size: const Size(390, 812),
          scale: 1,
          theme: LingferThemeKind.light,
          welcome: true,
        );
        await tap(tester, find.text(LingferWelcomeStrings.toShelf));
        expect(find.byType(LibraryScreen), findsOneWidget);
        // Restart the widget tree against the same on-device library.
        final db = ProviderScope.containerOf(
          tester.element(find.byType(LingferApp)),
          listen: false,
        ).read(appDatabaseProvider);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        final prefs = await SharedPreferences.getInstance();
        await prefs.reload();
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
        expect(find.byType(LibraryScreen), findsOneWidget);
        await tester.tap(find.text(LingferStrings.tabSettings));
        await tester.pumpAndSettle();
        final replay = find.text(LingferStrings.replayOnboarding);
        await tester.scrollUntilVisible(
          replay,
          180,
          scrollable: find.byType(Scrollable).first,
        );
        await tap(tester, replay);
        await tap(tester, find.text(LingferStrings.langEnglish));
        await tap(tester, find.text(LingferWelcomeStrings.done));
        expect(find.byType(SettingsScreen), findsOneWidget);
        expect(find.text(LingferStrings.onboardingStep1Title), findsNothing);
      } finally {
        await close(tester);
      }
    },
  );

  testWidgets('non-English selection still opens the library in a single tap', (
    tester,
  ) async {
    try {
      await showShell(
        tester,
        platform: TargetPlatform.android,
        size: const Size(320, 610),
        scale: 1.4,
        theme: LingferThemeKind.light,
        welcome: true,
      );
      await tap(tester, find.text(LingferStrings.langJapanese));
      final scope = ProviderScope.containerOf(
        tester.element(find.byType(LibraryScreen)),
      );
      expect(
        scope.read(readingPrefsProvider).readingLanguage,
        ReadingLanguage.japanese,
      );
    } finally {
      await close(tester);
    }
  });
}
