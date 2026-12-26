import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/features/library/ui/add_content_sheet.dart';

void main() {
  for (final (name, platform, size, ime, folded) in [
    ('short iPhone', TargetPlatform.iOS, const Size(650, 250), 60.0, false),
    ('narrow scene', TargetPlatform.iOS, const Size(230, 420), 0.0, false),
    (
      'folded right pane',
      TargetPlatform.android,
      const Size(720, 440),
      0.0,
      true,
    ),
    ('Android IME', TargetPlatform.android, const Size(393, 360), 130.0, false),
  ]) {
    testWidgets('every add action remains reachable on $name', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final anchor = GlobalKey();
      final selections = <BookshelfAddAction?>[];
      const safe = EdgeInsets.fromLTRB(40, 30, 26, 20);
      await tester.pumpWidget(
        MaterialApp(
          theme: LingferAppTheme.buildMaterialTheme(
            LingferThemeKind.light,
          ).copyWith(platform: platform),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              padding: safe,
              viewInsets: EdgeInsets.only(bottom: ime),
              highContrast: true,
              disableAnimations: true,
              textScaler: const TextScaler.linear(2.2),
              displayFeatures: [
                if (folded)
                  ui.DisplayFeature(
                    bounds: Rect.fromLTWH(350, 0, 20, size.height),
                    type: ui.DisplayFeatureType.hinge,
                    state: ui.DisplayFeatureState.postureFlat,
                  ),
              ],
            ),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => SafeArea(
                child: Align(
                  alignment: Alignment.topRight,
                  child: IconButton(
                    key: anchor,
                    icon: const Icon(Icons.add),
                    onPressed: () async {
                      selections.add(
                        await showBookshelfAddMenu(
                          context: context,
                          anchorKey: anchor,
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(anchor));
      await tester.pumpAndSettle();
      final popover = platform == TargetPlatform.iOS || folded;
      if (popover) {
        final rect = tester.getRect(
          find.byKey(const Key('p1_anchored_add_menu')),
        );
        expect(rect.left, greaterThanOrEqualTo(folded ? 370 : safe.left));
        expect(rect.right, lessThanOrEqualTo(size.width - safe.right));
        expect(rect.top, greaterThanOrEqualTo(safe.top));
        expect(rect.bottom, lessThanOrEqualTo(size.height - safe.bottom - ime));
      }
      for (final name in [
        LingferStrings.p1ImportFile,
        LingferStrings.p1CameraOcr,
        LingferStrings.p1PickPhotos,
        LingferStrings.p1CuratedBooks,
      ]) {
        final item = find.text(name);
        await Scrollable.ensureVisible(tester.element(item), alignment: .5);
        await tester.pumpAndSettle();
        expect(item.hitTestable(), findsOneWidget);
        expect(find.bySemanticsLabel(name), findsOneWidget);
        expect(
          tester.getCenter(item).dy,
          lessThan(size.height - ime - safe.bottom),
        );
      }
      await tester.tap(find.text(LingferStrings.p1CuratedBooks));
      await tester.pumpAndSettle();
      expect(selections, [BookshelfAddAction.browseCatalog]);
      await tester.tap(find.byKey(anchor));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(selections.last, BookshelfAddAction.importFile);
      expect(tester.takeException(), isNull);
    });
  }
}
