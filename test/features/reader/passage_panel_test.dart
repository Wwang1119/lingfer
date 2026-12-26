import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/features/reader/ui/passage_comprehension_sheet.dart';

import 'passage_fixture.dart';

void main() {
  testWidgets(
    'interrupt a live translation, keep the guide and retry only on tap',
    (tester) async {
      final fixture = PassageFixture();
      await fixture.mount(tester, holdFirst: true);
      expect(find.text(partialPassage), findsOneWidget);
      expect(find.text(LingferPassageStrings.translating), findsOneWidget);
      await tapPassage(tester, find.text(LingferPassageStrings.stop));
      expect(find.text(partialPassage), findsNothing);
      expect(find.text(LingferPassageStrings.stopped), findsOneWidget);
      expect(
        await tester.runAsync(
          () => fixture.db.select(fixture.db.aiCache).get(),
        ),
        isEmpty,
      );
      await tapPassage(tester, find.text(LingferStrings.aiPassageGuide));
      expect(find.text(guidePassage), findsOneWidget);
      await tapPassage(tester, find.text(LingferStrings.passageTranslationTab));
      expect(fixture.requests, ['contextual_translate', 'passage_explain']);
      await tapPassage(tester, find.text(LingferStrings.retry));
      expect(find.text(translatedPassage), findsOneWidget);
      expect(find.text(LingferPassageStrings.translating), findsNothing);
      expect(fixture.requests, [
        'contextual_translate',
        'passage_explain',
        'contextual_translate',
      ]);
      if (fixture.held.hasListener) await fixture.held.close();
      await tester.pumpAndSettle();
      expect(find.text(translatedPassage), findsOneWidget);
    },
  );

  testWidgets(
    'small Android and large text keep both tabs and close reachable',
    (tester) async {
      final fixture = PassageFixture();
      await fixture.mount(
        tester,
        size: const Size(302, 540),
        scale: 2.2,
        platform: TargetPlatform.android,
        holdFirst: true,
      );
      await tapPassage(tester, find.text(LingferStrings.aiPassageGuide));
      expect(find.text(guidePassage), findsOneWidget);
      await tapPassage(tester, find.text(LingferStrings.passageTranslationTab));
      expect(find.text(partialPassage), findsOneWidget);
      await tapPassage(tester, find.byIcon(CupertinoIcons.xmark));
      expect(find.byType(PassageComprehensionSheet), findsNothing);
      expect(fixture.requests, hasLength(2));
    },
  );

  testWidgets('short landscape drawer still lets the user stop and retry', (
    tester,
  ) async {
    final fixture = PassageFixture();
    await fixture.mount(
      tester,
      size: const Size(680, 292),
      scale: 2,
      holdFirst: true,
    );
    await tapPassage(tester, find.text(LingferPassageStrings.stop));
    await tapPassage(tester, find.text(LingferStrings.retry));
    expect(find.text(translatedPassage), findsOneWidget);
  });

  testWidgets('the two tabs remember independent long reading offsets', (
    tester,
  ) async {
    final fixture = PassageFixture();
    await fixture.mount(tester, repeat: 35);
    final scroll = tester.widget<ListView>(find.byType(ListView)).controller!;
    expect(scroll.position.maxScrollExtent, greaterThan(600));
    scroll.jumpTo(530);
    await tester.pumpAndSettle();
    await tapPassage(tester, find.text(LingferStrings.aiPassageGuide));
    expect(scroll.offset, 0);
    await tapPassage(tester, find.text(LingferStrings.passageTranslationTab));
    expect(scroll.offset, 530);
    expect(fixture.requests, hasLength(2));
  });

  testWidgets(
    'very long passages translate fully while guide explains the limit',
    (tester) async {
      final fixture = PassageFixture();
      await fixture.mount(tester, passage: sourcePassage * 67);
      expect(fixture.requests, [
        'contextual_translate',
        'contextual_translate',
      ]);
      expect(
        find.text('$translatedPassage\n$translatedPassage'),
        findsOneWidget,
      );
      await tapPassage(tester, find.text(LingferStrings.aiPassageGuide));
      expect(find.textContaining('3,600'), findsOneWidget);
      expect(find.text(LingferStrings.retry), findsNothing);
      expect(fixture.requests, hasLength(2));
    },
  );

  testWidgets(
    'opening disclosure is local and approval retries the current tab once',
    (tester) async {
      final fixture = PassageFixture();
      await fixture.mount(tester, enabled: false);
      expect(find.text(LingferPassageStrings.consent), findsOneWidget);
      await tapPassage(tester, find.text(LingferLookupStrings.consent));
      await tester.binding.handlePopRoute();
      await pumpPassage(tester);
      expect(fixture.requests, isEmpty);
      await tapPassage(tester, find.text(LingferStrings.aiPassageGuide));
      expect(fixture.requests, isEmpty);
      await tapPassage(tester, find.text(LingferLookupStrings.consent));
      await tapPassage(tester, find.byKey(const Key('allow_aliyun_ai')));
      await tester.binding.handlePopRoute();
      await pumpPassage(tester);
      expect(fixture.requests, ['passage_explain']);
      await tapPassage(tester, find.text(LingferStrings.passageTranslationTab));
      expect(fixture.requests, ['passage_explain', 'contextual_translate']);
      expect(find.text(translatedPassage), findsOneWidget);
    },
  );
}
