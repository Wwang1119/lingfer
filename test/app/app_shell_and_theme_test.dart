import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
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
import 'package:lingfer/features/reader/ui/selection_floating_capsule.dart';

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

  testWidgets('Stage G2: SelectionFloatingCapsule renders [译文 | 导读 | ⋯] without clipping on Fold5 344dp outer width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(344 * 3, 800 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    var translated = false;
    var explained = false;
    var boxed = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.light),
        home: Scaffold(
          body: Center(
            child: SelectionFloatingCapsule(
              selectedText: 'Attention mechanisms allow modeling dependencies.',
              onTranslate: () => translated = true,
              onExplain: () => explained = true,
              onEnterBoxSelect: () => boxed = true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(LingferStrings.passageTranslationTab), findsOneWidget);
    expect(find.text(LingferStrings.aiPassageGuide), findsOneWidget);
    expect(find.text('⋯'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text(LingferStrings.passageTranslationTab));
    expect(translated, isTrue);
    await tester.tap(find.text(LingferStrings.aiPassageGuide));
    expect(explained, isTrue);

    await tester.tap(find.text('⋯'));
    await tester.pumpAndSettle();
    expect(find.text(LingferStrings.copyText), findsOneWidget);
    expect(find.textContaining(LingferStrings.boxSelectPdf), findsOneWidget);

    await tester.tap(find.textContaining(LingferStrings.boxSelectPdf));
    await tester.pumpAndSettle();
    expect(boxed, isTrue);
  });
}
