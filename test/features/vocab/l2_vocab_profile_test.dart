import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/core/db/tables.dart';
import 'package:lingfer/core/db/vocab_dao.dart';
import 'package:lingfer/features/lexicon/data/lexicon_repository.dart';
import 'package:lingfer/features/lexicon/domain/gloss_selector.dart';
import 'package:lingfer/features/lexicon/domain/lexicon_models.dart';
import 'package:lingfer/features/settings/data/reading_prefs.dart';
import 'package:lingfer/features/settings/ui/settings_screen.dart';
import 'package:lingfer/features/vocab/data/vocab_service.dart';
import 'package:lingfer/features/vocab/ui/vocab_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'l2_vocab_profile_domain_test.dart';

void main() {
  testWidgets(
    'L2 UI & reversible flows: existing-user default, undo known, relearn restores prompt, adaptive switch restores level grading, and impact-disclosed stats reset preserves vocab & review',
    (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'lingfer.v2.onboarding_done': true,
        'lingfer.v2.user_level': 4, // CET-6
      });
      final sharedPrefs = await SharedPreferences.getInstance();
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final lexicon = buildL2TestLexicon();
      final offlineAi =
          AiClient(vocabDao: db.vocabDao, proxyUrl: '', appSecret: '');
      final svc = VocabService(vocabDao: db.vocabDao, aiClient: offlineAi);
      final now = DateTime(2026, 12, 20, 10);

      await db.vocabDao.markWordKnown(
        'ubiquitous',
        now,
        source: VocabStateSource.manual,
      );
      expect(
        selectGlosses(
          paragraph: 'Ubiquitous sensors monitored the trial.',
          userLevel: 4,
          density: GlossDensity.high,
          knownLemmas: await db.vocabDao.getKnownLemmas(),
          vocabLemmas: const <String>{},
          lexicon: lexicon,
        ),
        isEmpty,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            sharedPreferencesProvider.overrideWithValue(sharedPrefs),
            aiClientProvider.overrideWithValue(offlineAi),
            lexiconDataSourceProvider.overrideWith((_) async => lexicon),
          ],
          child: MaterialApp(
            theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.light),
            home: const VocabScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        ProviderScope.containerOf(tester.element(find.byType(VocabScreen)))
            .read(readingPrefsProvider)
            .adaptiveGlossEnabled,
        isFalse,
      );

      await tester.tap(find.text(LingferStrings.vocabTabMasteredLabel));
      await tester.pumpAndSettle();
      expect(find.text('ubiquitous'), findsOneWidget);
      expect(find.text('手动标为认识'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey<String>('undo_known_tile_btn_ubiquitous')),
      );
      await tester.pumpAndSettle();
      expect(await db.vocabDao.getKnownLemmas(), isEmpty);
      expect(
        selectGlosses(
          paragraph: 'Ubiquitous sensors monitored the trial.',
          userLevel: 4,
          density: GlossDensity.high,
          knownLemmas: await db.vocabDao.getKnownLemmas(),
          vocabLemmas: const <String>{},
          lexicon: lexicon,
        )
            .single
            .lemma,
        'ubiquitous',
      );

      await svc.saveWordToVocab(
        lemma: 'cohort',
        surface: 'cohort',
        sentence: 'The cohort was randomized.',
        bookId: 'b1',
        paragraphId: 'p1',
        dictSense: 'n. 受试队列',
        now: now,
      );
      await db.vocabDao.upsertReviewState(
        ReviewStatesCompanion.insert(
          vocabId: (await db.vocabDao.getVocabByLemma('cohort'))!.id,
          ease: 2.6,
          intervalDays: 12,
          repetitions: 3,
          dueAt: now.add(const Duration(days: 12)),
        ),
      );
      await svc.markWordKnownOrMastered('cohort', now: now);
      await tester.pumpAndSettle();
      expect(find.text('cohort'), findsOneWidget);
      await tester.tap(find.text(LingferStrings.relearnAction));
      await tester.pumpAndSettle();
      final revisitGlosses = selectGlosses(
        paragraph: 'The cohort was randomized.',
        userLevel: 6,
        density: GlossDensity.low,
        knownLemmas: await db.vocabDao.getKnownLemmas(),
        vocabLemmas: <String>{
          for (final v in await db.vocabDao.getAllVocabWithSource())
            if (!v.isMastered) v.entry.lemma,
        },
        lexicon: lexicon,
      );
      expect(revisitGlosses.single.kind, GlossKind.revisit);

      await svc.recordActiveWordLookup(
        lemma: 'significant',
        now: now.subtract(const Duration(days: 1)),
      );
      await svc.recordActiveWordLookup(lemma: 'significant', now: now);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            sharedPreferencesProvider.overrideWithValue(sharedPrefs),
            aiClientProvider.overrideWithValue(offlineAi),
            lexiconDataSourceProvider.overrideWith((_) async => lexicon),
          ],
          child: MaterialApp(
            theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.light),
            home: const SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final container =
          ProviderScope.containerOf(tester.element(find.byType(SettingsScreen)));
      final boostStreamVal = <String>{'significant'};

      await tester.scrollUntilVisible(
        find.byKey(const Key('settings_adaptive_gloss_switch')),
        140,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings_adaptive_gloss_switch')));
      await tester.pumpAndSettle();
      expect(container.read(readingPrefsProvider).adaptiveGlossEnabled, isTrue);
      expect(
        selectGlosses(
          paragraph: 'The difference was significant.',
          userLevel: 4,
          density: GlossDensity.high,
          knownLemmas: const <String>{},
          vocabLemmas: const <String>{},
          lexicon: lexicon,
          personalBoostLemmas: boostStreamVal,
        )
            .map((g) => g.lemma),
        contains('significant'),
      );

      await tester.tap(find.byKey(const Key('settings_adaptive_gloss_switch')));
      await tester.pumpAndSettle();
      expect(container.read(readingPrefsProvider).adaptiveGlossEnabled, isFalse);
      expect(
        selectGlosses(
          paragraph: 'The difference was significant.',
          userLevel: 4,
          density: GlossDensity.high,
          knownLemmas: const <String>{},
          vocabLemmas: const <String>{},
          lexicon: lexicon,
        ),
        isEmpty,
      );

      await tester.ensureVisible(
        find.byKey(const Key('settings_reset_personal_stats_row')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('settings_reset_personal_stats_row')),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(LingferProfileStrings.resetPersonalStatsSheetTitle),
        findsOneWidget,
      );
      expect(find.textContaining('完整保留'), findsOneWidget);

      await tester.tap(
        find.byKey(const Key('confirm_reset_personal_stats_button')),
      );
      await tester.pumpAndSettle();

      final resetProf = (await db.vocabDao.getVocabProfile('significant'))!;
      expect(resetProf.recentLookupDays, isEmpty);
      expect(resetProf.recentFirstAttemptLapses, 0);
      final preservedCohort =
          (await db.vocabDao.getVocabWithSourceByLemma('cohort'))!;
      expect(preservedCohort.entry.sentence, 'The cohort was randomized.');
      expect(preservedCohort.reviewState, isNotNull);
    },
  );
}
