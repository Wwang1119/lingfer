import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/developer_strings.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/features/settings/ui/component_preview_screen.dart';

void main() {
  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets(
      '$platform the gallery stays local across themes and wraps at 220%',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = platform == TargetPlatform.iOS
            ? const Size(735, 320)
            : const Size(310, 590);
        tester.platformDispatcher.textScaleFactorTestValue = 2.2;
        addTearDown(() {
          tester.view.reset();
          tester.platformDispatcher.clearTextScaleFactorTestValue();
        });
        // A preview must not need an application database or preferences.
        await tester.pumpWidget(
          MaterialApp(
            theme: LingferAppTheme.buildMaterialTheme(
              LingferThemeKind.light,
            ).copyWith(platform: platform),
            home: const ComponentPreviewScreen(),
          ),
        );
        await tester.pumpAndSettle();
        Future<void> tap(Finder target) async {
          await Scrollable.ensureVisible(tester.element(target), alignment: .5);
          await tester.pumpAndSettle();
          await tester.tap(target);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }

        for (final (title, kind) in [
          (LingferStrings.themeSepia, LingferThemeKind.sepia),
          (LingferStrings.themeDark, LingferThemeKind.dark),
          (LingferStrings.themeLight, LingferThemeKind.light),
        ]) {
          await tap(find.text(title));
          final word = tester.element(
            find.text(LingferDeveloperStrings.sampleWord),
          );
          expect(LingferAppTheme.paletteOf(word).kind, kind);
        }
        final save = find.byKey(const Key('gallery_save'));
        await tap(save);
        expect(find.text(LingferDeveloperStrings.sampleSaved), findsOneWidget);
        await tap(save);
        expect(find.text(LingferStrings.addToVocab), findsOneWidget);
        await tap(find.byKey(const Key('gallery_known')));
        expect(
          find.text(LingferProfileStrings.undoKnownAction),
          findsOneWidget,
        );
        await tap(find.byKey(const Key('gallery_dictionary')));
        expect(find.text(LingferDeveloperStrings.sampleUsage), findsOneWidget);
        await tap(find.text(LingferStrings.close));
        expect(find.text(LingferDeveloperStrings.sampleUsage), findsNothing);
      },
    );
  }
}
