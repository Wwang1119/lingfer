import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/app.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/features/importer/data/v1_migration_service.dart';
import 'package:lingfer/features/library/data/booklist_repository.dart';

void main() {
  testWidgets('three bottom tabs switch cleanly and theme updates live', (
    tester,
  ) async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          v1MigrationBannerProvider.overrideWith((_) async => 0),
          booklistCatalogProvider.overrideWith((_) async => const <BooklistItem>[]),
        ],
        child: const LingferApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Library tab is shown initially
    expect(find.text(LingferStrings.emptyLibraryTitle), findsOneWidget);

    // Switch to Vocab tab
    await tester.tap(find.text(LingferStrings.tabVocab));
    await tester.pumpAndSettle();
    expect(find.text(LingferStrings.noVocabTitle), findsOneWidget);

    // Switch to Settings tab
    await tester.tap(find.text(LingferStrings.tabSettings));
    await tester.pumpAndSettle();
    expect(find.text(LingferStrings.myLevelSetting), findsOneWidget);

    // Switch theme to Sepia and Dark
    await tester.tap(find.text(LingferStrings.themeSepia));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(LingferApp)),
    );
    expect(container.read(themeKindProvider), LingferThemeKind.sepia);

    await tester.tap(find.text(LingferStrings.themeDark));
    await tester.pumpAndSettle();
    expect(container.read(themeKindProvider), LingferThemeKind.dark);

    // Scroll down to Debug Component Gallery and verify all 6 base components render
    await tester.scrollUntilVisible(
      find.text(LingferStrings.debugComponentGallery),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(LingferStrings.debugComponentGallery));
    await tester.pumpAndSettle();
    expect(find.text('ubiquitous'), findsOneWidget);
    expect(find.text('Pride and Prejudice'), findsOneWidget);
    expect(find.text(LingferStrings.levelGre), findsOneWidget);
  });

  testWidgets('Phase E: floating capsule nav and AddContentSheet rounded drawer work cleanly', (
    tester,
  ) async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          v1MigrationBannerProvider.overrideWith((_) async => 0),
          booklistCatalogProvider.overrideWith((_) async => const <BooklistItem>[]),
        ],
        child: const LingferApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Tap the top-right '+' button to open the Phase E rounded AddContentSheet drawer
    await tester.tap(find.byIcon(CupertinoIcons.add));
    await tester.pumpAndSettle();

    expect(find.text(LingferStrings.addReadingContentTitle), findsOneWidget);
    expect(find.text(LingferStrings.addDocCardTitle), findsOneWidget);
    expect(find.text(LingferStrings.addOcrCardTitle), findsOneWidget);
    expect(find.text(LingferStrings.addCatalogCardTitle), findsOneWidget);

    // Tap OCR card to inspect longitudinal Camera / Photos sub-cards
    await tester.tap(find.text(LingferStrings.addOcrCardTitle));
    await tester.pumpAndSettle();
    expect(find.text(LingferStrings.importFromCamera), findsOneWidget);
    expect(find.text(LingferStrings.importFromPhotos), findsOneWidget);
  });
}
