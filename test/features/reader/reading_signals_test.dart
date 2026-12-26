import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/vocab_dao.dart';
import 'package:lingfer/features/lexicon/data/lexicon_repository.dart';
import 'package:lingfer/features/lexicon/domain/gloss_selector.dart';
import 'package:lingfer/features/lexicon/domain/lexicon_models.dart';
import 'package:lingfer/features/reader/domain/reading_signals.dart';
import 'package:lingfer/features/settings/data/reading_prefs.dart';
import 'package:lingfer/features/vocab/data/vocab_service.dart';
import 'package:lingfer/features/vocab/domain/vocab_profile_explainer.dart';

import '../learning_sync/learning_journal_test.dart'
    show save, vocabulary, date;
import '../vocab/l2_vocab_profile_domain_test.dart' show buildL2TestLexicon;

void main() {
  late AppDatabase db;
  late VocabDao dao;
  late SqliteLexiconRepository lexicon;
  late ReadingSignals signals;
  var enabled = true;
  setUp(() {
    enabled = true;
    db = AppDatabase.inMemory();
    dao = db.vocabDao;
    lexicon = SqliteLexiconRepository.openFile(
      dbPath: 'assets/lexicon/lexicon.db',
    );
    signals = ReadingSignals(
      dao,
      source: () => enabled ? (now: date, lexicon: lexicon) : null,
    );
  });
  tearDown(() async {
    signals.dispose();
    await db.close();
    lexicon.close();
  });

  Future<void> repeated(String lemma) async {
    for (final delta in [5, 1]) {
      await dao.upsertActiveLookupProfile(
        lemma: lemma,
        now: date.subtract(Duration(days: delta)),
      );
    }
  }

  test(
    'word forms are shared by the real dictionary and batched reading hints',
    () async {
      final expected = {
        'went': 'go',
        'ran': 'run',
        'children': 'child',
        'women': 'woman',
        'sought': 'seek',
        'banks': 'bank',
        'was': 'be',
      };
      // Warm hit and miss paths as well as multiple 400-term batches.
      expect(lexicon.lemmaOf('ran'), 'run');
      expect(lexicon.lemmaOf('qzzznonsense'), isNull);
      final forms = [
        'ran',
        for (var i = 0; i < 842; i++) 'fixture$i',
        ...expected.keys,
      ];
      expect(lexicon.baseLemmasFor(forms), expected.values.toSet());
      expect(lexicon.baseLemmasFor(forms.reversed), expected.values.toSet());
      for (final lemma in expected.values) {
        await repeated(lemma);
      }
      await repeated('absent');
      expect(
        await signals.replace([
          "Went, ran. Children’s books, women, sought, banks, was.",
        ]),
        isTrue,
      );
      expect(signals.value.keys, unorderedEquals(expected.values));
      expect(signals.value.values.every((s) => s.needsExtraHelp), isTrue);
      expect(await signals.refresh(), isFalse);
      expect(await signals.replace(['go running, tried stopping']), isTrue);
      expect(signals.value.keys, unorderedEquals(['go', 'run']));
      final candidates = extractWindowCandidateLemmasFromTexts([
        'tried stopping happier happiest',
      ]);
      expect(candidates, containsAll(['try', 'stop', 'happy']));
    },
  );

  test(
    'only matched local profiles and reviews cross the batch boundaries',
    () async {
      await save(db);
      await repeated('start');
      await repeated('end');
      final forms = [
        'start',
        for (var i = 0; i < 899; i++) 'filler$i',
        'bank',
        'end',
      ];
      final local = await dao.getAdaptiveSignalsForLemmasBatch(
        forms,
        asOf: date,
      );
      expect(local.keys, unorderedEquals(['start', 'bank', 'end']));
      expect(local['end']!.lookupDays14d, 2);
      expect(
        await dao.getAdaptiveSignalsForLemmasBatch(forms, language: 'fr'),
        isEmpty,
      );
      expect(
        await dao.getAdaptiveSignalsForLemmasBatch(forms, profileId: 'other'),
        isEmpty,
      );
    },
  );

  test(
    'a delayed chapter, disable or disposal cannot publish stale signals',
    () async {
      await repeated('bank');
      await repeated('chair');
      final gate = Completer<void>();
      final locked = Completer<void>();
      final lock = db.transaction(() async {
        locked.complete();
        await gate.future;
      });
      await locked.future;
      final old = signals.replace(['bank']);
      final next = signals.replace(['chair']);
      gate.complete();
      await lock;
      expect(await old, isFalse);
      expect(await next, isTrue);
      expect(signals.value.keys, ['chair']);
      final delayed = signals.replace(['bank']);
      enabled = false;
      await signals.refresh();
      await delayed;
      expect(signals.value, isEmpty);
      enabled = true;
      await signals.refresh();
      expect(signals.value.keys, ['bank']);
      final last = signals.replace(['chair']);
      signals.dispose();
      await last;
      expect(signals.value, isEmpty);
    },
  );

  test(
    'reset removes extra hints but preserves the last review and due date',
    () async {
      await save(db, lemma: 'significant');
      final service = vocabulary(db);
      await service.submitReviewGrade(
        item: (await dao.getAllVocabWithSource()).single,
        grade: 1,
        now: date,
      );
      final before = (await dao.getAllVocabWithSource()).single;
      final dictionary = buildL2TestLexicon();
      GlossKind hint({bool enabled = true}) => selectGlosses(
        paragraph: 'Significant evidence.',
        userLevel: 4,
        density: GlossDensity.high,
        knownLemmas: const {},
        vocabLemmas: const {'significant'},
        lexicon: dictionary,
        adaptiveEnabled: enabled,
        profileSignals: signals.value,
        personalBoostLemmas: enabled ? const {} : const {'significant'},
      ).single.kind;
      await signals.replace(['significant']);
      expect(hint(), GlossKind.regular);
      expect(hint(enabled: false), GlossKind.revisit);
      await service.resetPersonalizationStats();
      await signals.refresh();
      expect(hint(), GlossKind.revisit);
      final after = (await dao.getAllVocabWithSource()).single;
      expect(after.reviewState, before.reviewState);
      expect(
        after.profile!.lastReviewOutcome,
        before.profile!.lastReviewOutcome,
      );
      final explanation = explainWordProfileAndGloss(
        profile: after.profile,
        isKnownOrMastered: false,
        isLearningInVocab: true,
        wordLevel: 3,
        prefs: const ReadingPrefs(adaptiveGlossEnabled: true),
        asOf: date,
      );
      expect(explanation.glossReason, contains('虚线'));
      expect(explanation.activityFacts, contains('上次复习没答上来'));
      expect(shouldPromoteByPersonalProfile(after.profile, date), isFalse);
    },
  );

  test(
    'a later correct review stops the old lapse from masking stable recall',
    () {
      const signal = AdaptiveWordSignal(
        lemma: 'bank',
        lastReviewOutcome: 'remembered',
        recentFirstAttemptLapses: 1,
        repetitions: 3,
      );
      expect(signal.needsExtraHelp, isFalse);
      expect(signal.isSteadilyRemembered, isTrue);
    },
  );
}
