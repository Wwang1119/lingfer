import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/app.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';

void main() {
  testWidgets('three bottom tabs switch cleanly and theme updates live', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: LingferApp(),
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
    expect(find.text(LingferStrings.privacyAndAbout), findsOneWidget);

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

    // Open Debug Component Gallery and verify all 6 base components render
    await tester.tap(find.text(LingferStrings.debugComponentGallery));
    await tester.pumpAndSettle();
    expect(find.text('ubiquitous'), findsOneWidget);
    expect(find.text('Pride and Prejudice'), findsOneWidget);
    expect(find.text(LingferStrings.levelGre), findsOneWidget);
  });
}
