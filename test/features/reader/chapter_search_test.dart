import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/features/reader/domain/reader_chapter_index.dart';

import 'chapter_search_fixture.dart';

void main() {
  test('titles and ordinal queries return original positions in the book', () {
    final idx = ReaderChapterIndex([
      'Page 11',
      'Page 12',
      'Page 14',
      'Last Page',
    ]);
    expect(idx.match('＃０２'), [1]);
    expect(idx.match('  #4 '), [3]);
    expect(idx.match('#5'), isEmpty);
    expect(idx.match(' 1 '), [0, 1, 2]);
    expect(idx.match('14'), [2]);
    expect(idx.match(' PAGE    Last '), [3]);
    expect(idx.match('0x02'), isEmpty);
    expect(idx.match(''), [0, 1, 2, 3]);
  });

  const platforms = TargetPlatformVariant({
    TargetPlatform.android,
    TargetPlatform.iOS,
  });
  testWidgets(
    'open at current chapter, clear search, locate and open second duplicate title by index',
    (tester) async {
      final selected = <int>[];
      await showChapters(
        tester,
        size: const Size(320, 630),
        scale: 1.55,
        onChapter: selected.add,
      );
      final input = find.byKey(chapterSearch);
      final here = find.byKey(const ValueKey('reader_chapter_176'));
      expect(here.hitTestable(), findsOneWidget);
      await tester.enterText(input, 'missing');
      await tester.pumpAndSettle();
      expect(find.text(LingferReaderStrings.noMatch), findsOneWidget);
      await tester.tap(find.byKey(locateChapter));
      await tester.pumpAndSettle();
      expect(here.hitTestable(), findsOneWidget);
      await tester.enterText(input, 'quiet evening');
      await tester.pumpAndSettle();
      expect(find.text('A Quiet Evening'), findsNWidgets(2));
      expect(find.text('目录第 126 项'), findsOneWidget);
      expect(find.text('目录第 154 项'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('reader_chapter_153')));
      await tester.pumpAndSettle();
      expect(selected, [153]);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
    variant: platforms,
  );

  testWidgets(
    'short landscape keyboard, shortcuts and exact full-width chapter numbers',
    (tester) async {
      final selected = <int>[];
      await showChapters(
        tester,
        size: const Size(704, 326),
        scale: 1.7,
        onChapter: selected.add,
        extras: true,
      );
      expect(
        find.text(LingferReaderStrings.goBack).hitTestable(),
        findsOneWidget,
      );
      final input = find.byKey(chapterSearch);
      await tester.tap(input);
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 204);
      await tester.pumpAndSettle();
      expect(input.hitTestable(), findsOneWidget);
      await tester.enterText(input, '＃２４０');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      tester.view.viewInsets = const FakeViewPadding(bottom: 245);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      tester.view.resetViewInsets();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 45));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('reader_chapter_239')));
      await tester.pumpAndSettle();
      expect(selected, [239]);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
    variant: platforms,
  );
}
