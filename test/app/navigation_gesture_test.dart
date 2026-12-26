import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/shared/widgets/android_adaptive_nav.dart';
import 'package:lingfer/shared/widgets/editorial_segmented_bar.dart';
import 'package:lingfer/shared/widgets/floating_capsule_nav_bar.dart';
import 'package:lingfer/shared/widgets/selectable_action.dart';

class _Tabs {
  _Tabs(this.android);
  final bool android;
  final selected = ValueNotifier(0);
  final reduce = ValueNotifier(false);
  final commits = <int>[];
  Finder get indicator => find.byKey(
    Key(
      android
          ? 'android_m3_sliding_indicator'
          : 'floating_nav_sliding_indicator',
    ),
  );
  void commit(int next) {
    commits.add(next);
    selected.value = next;
  }

  Future<void> show(
    WidgetTester tester, {
    bool rtl = false,
    bool rail = false,
    double width = 360,
    double height = 200,
  }) async {
    addTearDown(selected.dispose);
    addTearDown(reduce.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.light),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: width,
              height: height,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: ListenableBuilder(
                  listenable: Listenable.merge([selected, reduce]),
                  builder: (context, _) => MediaQuery(
                    data: MediaQuery.of(
                      context,
                    ).copyWith(disableAnimations: reduce.value),
                    child: Directionality(
                      textDirection: rtl
                          ? TextDirection.rtl
                          : TextDirection.ltr,
                      child: rail
                          ? AndroidM3NavRail(
                              currentIndex: selected.value,
                              onTap: commit,
                            )
                          : android
                          ? AndroidM3BottomNavBar(
                              currentIndex: selected.value,
                              vocabBadgeCount: 174,
                              onTap: commit,
                            )
                          : FloatingCapsuleNavBar(
                              currentIndex: selected.value,
                              vocabBadgeCount: 174,
                              onTap: commit,
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<TestGesture> drag(WidgetTester tester, {bool rtl = false}) async {
    final start = tester.getCenter(find.text(LingferStrings.tabLibrary));
    final target = tester.getCenter(find.text(LingferStrings.tabSettings));
    final gesture = await tester.startGesture(start);
    await gesture.moveBy(Offset(rtl ? -30 : 30, 0));
    await gesture.moveTo(tester.getCenter(find.text(LingferStrings.tabVocab)));
    await tester.pump();
    expect(commits, isEmpty);
    await gesture.moveTo(target);
    await tester.pump();
    expect(commits, isEmpty);
    return gesture;
  }
}

void main() {
  for (final android in [true, false]) {
    final label = android ? 'M3' : 'Capsule';
    testWidgets(
      '$label scrubs across tabs without opening the middle route, cancel never commits',
      (tester) async {
        final tabs = _Tabs(android);
        await tabs.show(tester);
        final start = tester.getCenter(tabs.indicator).dx;
        final first = await tabs.drag(tester);
        expect(tester.getCenter(tabs.indicator).dx, greaterThan(start + 140));
        await first.cancel();
        await tester.pumpAndSettle();
        expect(tabs.commits, isEmpty);
        expect(tester.getCenter(tabs.indicator).dx, closeTo(start, .5));
        final second = await tabs.drag(tester);
        await second.up();
        await tester.pumpAndSettle();
        expect(tabs.commits, [2]);
        await tester.tap(find.text(LingferStrings.tabSettings));
        await tester.pumpAndSettle();
        expect(tabs.commits, [2, 2]);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '$label a new route or a second finger cancels the old destination',
      (tester) async {
        final tabs = _Tabs(android);
        await tabs.show(tester);
        final first = await tabs.drag(tester);
        tabs.selected.value = 1;
        await tester.pump();
        await first.up();
        await tester.pumpAndSettle();
        expect(tabs.commits, isEmpty);
        expect(
          tester.getCenter(tabs.indicator).dx,
          closeTo(tester.getCenter(find.text(LingferStrings.tabVocab)).dx, 2),
        );
        final second = await tabs.drag(tester);
        final other = await tester.startGesture(
          tester.getCenter(find.text(LingferStrings.tabVocab)),
        );
        await other.cancel();
        await second.up();
        await tester.pumpAndSettle();
        expect(tabs.commits, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '$label focus activation, exact badge and immediate reduced motion',
      (tester) async {
        final tabs = _Tabs(android);
        await tabs.show(tester);
        expect(find.text('99+'), findsOneWidget);
        expect(find.bySemanticsLabel('生词，今天待复习 174 个词'), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(tabs.commits, [1]);
        tabs.selected.value = 2;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 25));
        final before = tester.getCenter(tabs.indicator).dx;
        tabs.reduce.value = true;
        await tester.pump();
        final finalX = tester.getCenter(tabs.indicator).dx;
        expect(finalX, greaterThan(before));
        expect(
          finalX,
          closeTo(
            tester.getCenter(find.text(LingferStrings.tabSettings)).dx,
            2,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.getCenter(tabs.indicator).dx, finalX);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('$label uses local layout constraints and logical direction', (
      tester,
    ) async {
      final tabs = _Tabs(android);
      await tabs.show(tester, width: 228, rtl: true);
      expect(
        tester.getCenter(tabs.indicator).dx,
        closeTo(tester.getCenter(find.text(LingferStrings.tabLibrary)).dx, 2),
      );
      final gesture = await tabs.drag(tester, rtl: true);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(tabs.commits, [2]);
      expect(
        tester.getCenter(tabs.indicator).dx,
        closeTo(tester.getCenter(find.text(LingferStrings.tabSettings)).dx, 2),
      );
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets(
    'short folded rail brings an externally selected tab above the keyboard',
    (tester) async {
      final tabs = _Tabs(true);
      await tabs.show(tester, rail: true, height: 105);
      for (final index in [2, 0, 1]) {
        tabs.selected.value = index;
        await tester.pumpAndSettle();
        final label = [
          LingferStrings.tabLibrary,
          LingferStrings.tabVocab,
          LingferStrings.tabSettings,
        ][index];
        expect(find.text(label).hitTestable(), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a changed segment list cannot commit an old pointer, and keyboard activation selects once',
    (tester) async {
      final selected = <int>[];
      final value = ValueNotifier(false);
      addTearDown(value.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 300,
              child: ValueListenableBuilder(
                valueListenable: value,
                builder: (_, changed, _) => LingferEditorialSegmentedBar<int>(
                  value: 0,
                  items: [
                    const EditorialSegmentItem(value: 0, label: 'All'),
                    EditorialSegmentItem(
                      value: changed ? 2 : 1,
                      label: 'Selected',
                      countBadge: 107,
                    ),
                  ],
                  onChanged: selected.add,
                ),
              ),
            ),
          ),
        ),
      );
      final g = await tester.startGesture(tester.getCenter(find.text('All')));
      await g.moveBy(const Offset(30, 0));
      await g.moveTo(tester.getCenter(find.text('Selected')));
      await tester.pump();
      value.value = true;
      await tester.pump();
      await g.up();
      await tester.pumpAndSettle();
      expect(selected, isEmpty);
      expect(find.bySemanticsLabel('Selected，107'), findsOneWidget);
      expect(
        tester.getSize(find.byType(SelectableAction).first).height,
        greaterThanOrEqualTo(48),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(selected, [2]);
      expect(tester.takeException(), isNull);
    },
  );
}
