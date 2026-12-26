import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/core/db/tables.dart';
import 'package:lingfer/core/db/vocab_dao.dart';
import 'package:lingfer/features/reader/ui/reader_screen.dart';
import 'package:lingfer/features/vocab/ui/review_card_widgets.dart';
import 'package:lingfer/features/vocab/ui/review_controls.dart';
import '../learning_sync/learning_journal_test.dart' show vocabulary;
import 'detail_fixture.dart' show tapDetail, unmountDetail;
import 'review_fixture.dart';

void main() {
  final cloze = find.byKey(const Key('review_prompt_sentence_richtext'));
  final jump = find.byKey(const Key('review_revealed_source_jump'));
  final surface = find.byKey(const Key('review_revealed_surface_word'));
  final answer = find.text('河岸');
  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets(
      '$platform at 200% the blank scales and a missed question can be retried independently',
      (tester) async {
        final db = await mountReview(
          tester,
          platform: platform,
          size: const Size(320, 640),
          scale: 2,
        );
        try {
          final prompt = tester.widget<RichText>(cloze);
          expect(prompt.textScaler.scale(16), 32);
          expect(prompt.text.toPlainText(), contains('______'));
          expect(find.bySemanticsLabel(RegExp('填空')), findsOneWidget);
          expect(find.bySemanticsLabel(RegExp('正确答案')), findsNothing);
          final choices = find.byType(ReviewChoiceTile);
          expect(choices, findsNWidgets(4));
          for (int i = 0; i < 4; i++) {
            expect(
              tester.getSize(choices.at(i)).height,
              greaterThanOrEqualTo(48),
            );
          }
          final incorrect = find
              .byWidgetPredicate(
                (w) => w is ReviewChoiceTile && !w.choice.isCorrect,
              )
              .first;
          await tapDetail(tester, incorrect);
          expect(find.bySemanticsLabel(RegExp('回答错误')), findsOneWidget);
          expect(surface, findsOneWidget);
          expect(tester.getSize(jump).height, greaterThanOrEqualTo(48));
          final stale = tester.widget<ReviewControls>(
            find.byType(ReviewControls),
          );
          await tapDetail(tester, find.text(LingferVocabStrings.retryThisWord));
          expect(find.text(LingferStrings.reviewRequeueBadge), findsOneWidget);
          expect(surface, findsNothing);
          final first = (await db.vocabDao.getVocabWithSourceByLemma('bank'))!;
          expect(first.profile!.recentFirstAttemptLapses, 1);
          await tapDetail(tester, answer);
          stale.onGrade(true, true);
          await tester.pumpAndSettle();
          expect(find.text(LingferVocabStrings.reviewPractice), findsOneWidget);
          await tapDetail(tester, find.text(LingferStrings.reviewNextItem));
          expect(
            find.text(LingferStrings.reviewSummaryStats(1, 0)),
            findsOneWidget,
          );
          final after = (await db.vocabDao.getVocabWithSourceByLemma('bank'))!;
          expect(after.reviewState, first.reviewState);
          expect(after.isMastered, isFalse);
          expect(tester.takeException(), isNull);
        } finally {
          await unmountDetail(tester);
        }
      },
    );

    testWidgets(
      '$platform returning from source keeps the selected answer and writes only on advance',
      (tester) async {
        final db = await mountReview(
          tester,
          platform: platform,
          size: const Size(390, 812),
          scale: 1,
        );
        try {
          await tapDetail(tester, answer);
          await tapDetail(tester, jump);
          expect(
            tester
                .widget<ReaderScreen>(find.byType(ReaderScreen))
                .initialWordOffset,
            16,
          );
          expect(
            (await db.vocabDao.getVocabWithSourceByLemma(
              'bank',
            ))!.reviewState!.lastReviewedAt,
            isNull,
          );
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(surface, findsOneWidget);
          expect(
            tester.widget<ReviewControls>(find.byType(ReviewControls)).correct,
            isTrue,
          );
          await tapDetail(tester, find.text(LingferStrings.reviewNextItem));
          expect(
            find.text(LingferStrings.reviewSummaryStats(1, 1)),
            findsOneWidget,
          );
          expect(
            (await db.vocabDao.getVocabWithSourceByLemma(
              'bank',
            ))!.reviewState!.repetitions,
            1,
          );
          expect(tester.takeException(), isNull);
        } finally {
          await unmountDetail(tester);
        }
      },
    );
  }

  testWidgets(
    'after scrolling to a late choice the answer is visible in short landscape',
    (tester) async {
      await mountReview(
        tester,
        platform: TargetPlatform.iOS,
        size: const Size(740, 325),
        scale: 1.6,
      );
      try {
        await tapDetail(tester, find.byType(ReviewChoiceTile).last);
        expect(tester.getTopLeft(surface).dy, greaterThanOrEqualTo(56));
        expect(tester.getBottomLeft(surface).dy, lessThan(325));
        expect(surface.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        await unmountDetail(tester);
      }
    },
  );

  testWidgets(
    'landscape self-assessment never claims the other example is the answer',
    (tester) async {
      final db = await mountReview(
        tester,
        platform: TargetPlatform.android,
        size: const Size(670, 320),
        scale: 1.65,
        second: true,
      );
      try {
        expect(
          tester.widget<RichText>(cloze).text.toPlainText(),
          contains('temporary job'),
        );
        expect(find.byType(ReviewChoiceTile), findsNothing);
        await tapDetail(tester, find.text(LingferVocabStrings.reviewSelfCheck));
        expect(find.text(LingferVocabStrings.reviewNoContext), findsOneWidget);
        expect(find.text('河岸'), findsNothing);
        expect(find.textContaining('boats go by.'), findsOneWidget);
        final item = (await db.vocabDao.getVocabWithSourceByLemma('bank'))!;
        await db.vocabDao.updateSingleContextSense(
          vocabId: item.entry.id,
          contextId: item.contextForSource('town')!.id,
          contextSense: '银行',
          senseSource: VocabSenseSource.ai,
        );
        await tapDetail(tester, find.text(LingferVocabStrings.reviewRemember));
        expect(find.text(LingferVocabStrings.reviewChanged), findsOneWidget);
        expect(find.byType(ReviewChoiceTile), findsNWidgets(4));
        expect(surface, findsNothing);
        expect(
          (await db.vocabDao.getVocabWithSourceByLemma(
            'bank',
          ))!.reviewState!.repetitions,
          0,
        );
        expect(tester.takeException(), isNull);
      } finally {
        await unmountDetail(tester);
      }
    },
  );

  testWidgets(
    'a deleted card does not return when a reader comes back from its book',
    (tester) async {
      final db = await mountReview(
        tester,
        platform: TargetPlatform.iOS,
        size: const Size(390, 812),
        scale: 1,
      );
      try {
        await tapDetail(tester, answer);
        await tapDetail(tester, jump);
        await vocabulary(db).deleteSavedCard(
          (await db.vocabDao.getVocabWithSourceByLemma('bank'))!,
        );
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(surface, findsNothing);
        expect(find.text(LingferVocabStrings.reviewRemoved), findsOneWidget);
        expect(
          find.text(LingferVocabStrings.noReviewsFromSource),
          findsOneWidget,
        );
        expect(await db.vocabDao.getKnownLemmas(), isEmpty);
        expect(tester.takeException(), isNull);
      } finally {
        await unmountDetail(tester);
      }
    },
  );
}
