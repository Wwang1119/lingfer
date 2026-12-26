import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/features/library/ui/photo_selection_preview_sheet.dart';
import 'package:lingfer/features/library/ui/scan_page_tile.dart';

Future<void> open(
  WidgetTester tester,
  List<String> paths,
  List<List<String>?> accepted, {
  bool compact = false,
}) async {
  await tester.binding.setSurfaceSize(
    compact ? const Size(315, 580) : const Size(640, 760),
  );
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.light),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(compact ? 2 : 1),
          disableAnimations: compact,
        ),
        child: child!,
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            child: const Text('preview'),
            onPressed: () async {
              accepted.add(
                await PhotoSelectionPreviewSheet.show(
                  context: context,
                  initialPaths: paths,
                ),
              );
            },
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('preview'));
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

void main() {
  final confirm = find.byKey(const Key('p1_photo_preview_confirm'));
  const pages = [
    '/synthetic/a.png',
    '/synthetic/b.png',
    '/synthetic/a.png',
    '/synthetic/c.png',
  ];
  const platforms = TargetPlatformVariant({
    TargetPlatform.iOS,
    TargetPlatform.android,
  });
  testWidgets(
    'arrow reorders and removal preserve duplicate pages, including at 200%',
    (tester) async {
      final results = <List<String>?>[];
      await open(tester, pages, results, compact: true);
      expect(
        find.bySemanticsLabel(LingferShelfStrings.movePhoto(1, false)),
        findsOneWidget,
      );
      await tap(tester, find.byKey(const Key('scan-move-1-1')));
      await tap(tester, find.byKey(const Key('p1_photo_remove_2')));
      await tap(tester, find.byKey(const Key('scan-move-2-1')));
      await tap(tester, confirm);
      expect(results, [
        [pages[1], pages[3], pages[2]],
      ]);
      expect(find.text('preview'), findsOneWidget);
    },
    variant: platforms,
  );
  testWidgets(
    'press and drag into the third slot changes the committed order',
    (tester) async {
      final results = <List<String>?>[];
      await open(tester, pages, results);
      final start = tester.getCenter(find.byKey(const Key('scan-inspect-1')));
      final g = await tester.startGesture(start);
      await tester.pump(const Duration(milliseconds: 630));
      for (var step = 1; step <= 6; step++) {
        await g.moveTo(start + Offset(45.0 * step, 0));
        await tester.pump(const Duration(milliseconds: 120));
      }
      await g.up();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        tester
            .widgetList<ScanPageTile>(find.byType(ScanPageTile))
            .map((p) => p.key),
        [
          const ValueKey(1),
          const ValueKey(2),
          const ValueKey(0),
          const ValueKey(3),
        ],
      );
      await tap(tester, confirm);
      expect(results, [
        [pages[1], pages[2], pages[0], pages[3]],
      ]);
    },
    variant: platforms,
  );
  testWidgets(
    'inspect a page without dispatch, remove the last page to cancel',
    (tester) async {
      final results = <List<String>?>[];
      await open(tester, [pages.first], results, compact: true);
      expect(find.byKey(const Key('scan-move-1-1')), findsNothing);
      await tap(tester, find.byKey(const Key('scan-inspect-1')));
      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(results, isEmpty);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsNothing);
      await tap(tester, find.byKey(const Key('p1_photo_remove_1')));
      expect(results, [null]);
    },
    variant: platforms,
  );
}
