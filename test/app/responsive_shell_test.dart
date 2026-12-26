import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/tokens.dart';

import 'shell_fixture.dart';

Future<void> _reveal(WidgetTester tester, Finder target) async {
  await Scrollable.ensureVisible(tester.element(target), alignment: .3);
  await tester.pumpAndSettle();
  expect(target.hitTestable(), findsOneWidget);
}

void main() {
  for (final (platform, size) in [
    (TargetPlatform.iOS, const Size(320, 640)),
    (TargetPlatform.android, const Size(309, 710)),
    (TargetPlatform.android, const Size(730, 315)),
    (TargetPlatform.iOS, const Size(740, 320)),
  ]) {
    testWidgets(
      '$platform $size enlarged tabs, word filters and review remain reachable',
      (tester) async {
        try {
          await showShell(
            tester,
            platform: platform,
            size: size,
            scale: 2,
            theme: LingferThemeKind.dark,
          );
          expect(tester.takeException(), isNull);
          final tab = find.text(LingferStrings.tabVocab).last;
          expect(
            tester.getSemantics(tab).getSemanticsData().label,
            '生词，今天待复习 4 个词',
          );
          final sort = find.byKey(const Key('shelf_change_sort'));
          if (sort.evaluate().isEmpty) {
            await tester.scrollUntilVisible(
              sort,
              80,
              scrollable: find.byType(Scrollable).first,
            );
          }
          await _reveal(tester, sort);
          await tester.tap(sort);
          await tester.pumpAndSettle();
          expect(
            find.text(LingferStrings.shelfSortRecentAdded),
            findsOneWidget,
          );
          final catalog = find.text(LingferStrings.shelfFilterCatalog);
          await _reveal(tester, catalog);
          final filter = tester.renderObject<RenderParagraph>(catalog);
          expect(filter.didExceedMaxLines, isFalse);
          await tester.tap(catalog);
          await tester.pumpAndSettle();
          expect(
            find.byKey(const Key('p1_empty_filter_discovery_action')),
            findsOneWidget,
          );
          await tester.tap(find.text(LingferStrings.tabVocab).last);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final strip = find.byKey(const Key('vocab_source_chip_all'));
          await _reveal(tester, strip);
          expect(tester.getSize(strip).height, greaterThanOrEqualTo(44));
          final word = find.text('bank');
          await _reveal(tester, word);
          final start = find.byKey(const Key('vocab_start_review_button'));
          await _reveal(tester, start);
          expect(tester.getSize(start).height, greaterThanOrEqualTo(44));
          await tester.tap(start);
          await tester.pumpAndSettle();
          expect(find.text('1 / 4'), findsOneWidget);
          expect(tester.takeException(), isNull);
        } finally {
          debugDefaultTargetPlatformOverride = null;
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
        }
      },
    );
  }
}
