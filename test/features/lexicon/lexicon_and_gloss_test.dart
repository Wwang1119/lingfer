import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/core/db/tables.dart';
import 'package:lingfer/features/importer/data/pdf_importer.dart';
import 'package:lingfer/features/importer/domain/pdf_page_layout.dart';
import 'package:lingfer/features/lexicon/data/lexicon_repository.dart';
import 'package:lingfer/features/lexicon/domain/gloss_selector.dart';
import 'package:lingfer/features/lexicon/domain/lexicon_models.dart';
import 'package:lingfer/features/onboarding/domain/onboarding_samples.dart';
import 'package:lingfer/features/reader/domain/gloss_layout_resolver.dart';
import 'package:lingfer/features/reader/domain/pdf_page_gloss_controller.dart';
import 'package:lingfer/features/settings/data/reading_prefs.dart';
import 'package:lingfer/features/vocab/domain/vocab_profile_explainer.dart';

void main() {
  late SqliteLexiconRepository realLexicon;

  setUpAll(() {
    final stopwords = File('assets/lexicon/stopwords.txt')
        .readAsLinesSync()
        .map((s) => s.trim().toLowerCase())
        .where((s) => s.isNotEmpty)
        .toSet();
    realLexicon = SqliteLexiconRepository.openFile(
      dbPath: 'assets/lexicon/lexicon.db',
      stopwords: stopwords,
    );
  });

  tearDownAll(() {
    realLexicon.close();
  });

  test('T2.3 real ECDICT lexicon.db satisfies inflection and level specs', () {
    expect(realLexicon.lemmaOf('studies'), 'study');
    expect(realLexicon.lemmaOf('went'), 'go');

    final abandon = realLexicon.lookup('abandon');
    expect(abandon, isNotNull);
    expect(abandon!.level, lessThanOrEqualTo(3)); // gk=2 & cet4=3 -> min=2
    expect(abandon.shortZh, isNotEmpty);
    expect(abandon.shortZh.length, lessThanOrEqualTo(6));

    final acceleration = realLexicon.lookup('acceleration');
    expect(acceleration, isNotNull);
    expect(acceleration!.level, 3); // cet4 = 3

    final ubiquitous = realLexicon.lookup('ubiquitous');
    expect(ubiquitous, isNotNull);
    expect(ubiquitous!.level, greaterThan(3));
  });

  test('T2.4 selectGlosses covers inflections, proper nouns, density, known, and revisit', () {
    const paragraph =
        'The ubiquitous phenomena perplexed Pemberley scholars who scrutinized '
        'epistemological hypotheses while abandoning rudimentary assumptions '
        'across forty-five meticulous experiments in contemporary laboratories '
        'where ubiquitous anomalies persisted.';

    // 1. Proper noun "Pemberley" (mid-sentence capitalized, absent in lowercase) is skipped
    final highGlosses = selectGlosses(
      paragraph: paragraph,
      userLevel: 3,
      density: GlossDensity.high,
      knownLemmas: const <String>{},
      vocabLemmas: const <String>{},
      lexicon: realLexicon,
    );
    expect(highGlosses.any((g) => g.surface == 'Pemberley'), isFalse);

    // 2. Density caps: low <= medium <= high
    final lowGlosses = selectGlosses(
      paragraph: paragraph,
      userLevel: 3,
      density: GlossDensity.low,
      knownLemmas: const <String>{},
      vocabLemmas: const <String>{},
      lexicon: realLexicon,
    );
    final medGlosses = selectGlosses(
      paragraph: paragraph,
      userLevel: 3,
      density: GlossDensity.medium,
      knownLemmas: const <String>{},
      vocabLemmas: const <String>{},
      lexicon: realLexicon,
    );
    expect(lowGlosses.length, lessThanOrEqualTo(medGlosses.length));
    expect(medGlosses.length, lessThanOrEqualTo(highGlosses.length));

    // 3. Chapter deduplication under medium density
    final chapterSeen = <String>{};
    final firstPass = selectGlosses(
      paragraph: 'Ubiquitous computing creates ubiquitous interfaces.',
      userLevel: 3,
      density: GlossDensity.medium,
      knownLemmas: const <String>{},
      vocabLemmas: const <String>{},
      lexicon: realLexicon,
      chapterSeenLemmas: chapterSeen,
    );
    expect(firstPass.where((g) => g.lemma == 'ubiquitous'), hasLength(1));
    final secondPass = selectGlosses(
      paragraph: 'Another ubiquitous device appeared.',
      userLevel: 3,
      density: GlossDensity.medium,
      knownLemmas: const <String>{},
      vocabLemmas: const <String>{},
      lexicon: realLexicon,
      chapterSeenLemmas: chapterSeen,
    );
    expect(secondPass.where((g) => g.lemma == 'ubiquitous'), isEmpty);

    // 4. Known words are excluded; vocabLemmas emit revisit regardless of density
    final filtered = selectGlosses(
      paragraph: paragraph,
      userLevel: 3,
      density: GlossDensity.low,
      knownLemmas: const <String>{'ubiquitous', 'epistemological'},
      vocabLemmas: const <String>{'abandon'},
      lexicon: realLexicon,
    );
    expect(filtered.any((g) => g.lemma == 'ubiquitous'), isFalse);
    final revisitItems =
        filtered.where((g) => g.kind == GlossKind.revisit).toList();
    expect(revisitItems, hasLength(1));
    expect(revisitItems.single.surface, 'abandoning');
    expect(revisitItems.single.lemma, 'abandon');
  });

  test('T2.4 benchmark processes a 5,000-word chapter under 50 ms', () {
    const baseSentence =
        'Scholars scrutinized ubiquitous hypotheses while evaluating '
        'rudimentary empirical observations across contemporary disciplines. ';
    final buffer = StringBuffer();
    while (buffer.length < 36000) {
      buffer.write(baseSentence);
    }
    final fiveThousandWordText = buffer.toString();

    // Warm up SQLite cache on realistic chapter vocabulary
    selectGlosses(
      paragraph: baseSentence,
      userLevel: 3,
      density: GlossDensity.medium,
      knownLemmas: const <String>{},
      vocabLemmas: const <String>{},
      lexicon: realLexicon,
    );

    final sw = Stopwatch()..start();
    final res = selectGlosses(
      paragraph: fiveThousandWordText,
      userLevel: 3,
      density: GlossDensity.medium,
      knownLemmas: const <String>{},
      vocabLemmas: const <String>{},
      lexicon: realLexicon,
    );
    sw.stop();

    expect(res, isNotEmpty);
    expect(sw.elapsedMilliseconds, lessThan(50));
  });

  test('T2.6 resolveNonOverlappingGlosses drops lower priority collision and clamps margins', () {
    const lowerPrio = WordGloss(
      start: 0,
      end: 6,
      surface: 'modest',
      lemma: 'modest',
      shortZh: '谦虚的；适度的',
      level: 4,
      frq: 5000,
      kind: GlossKind.regular,
    );
    const higherPrio = WordGloss(
      start: 7,
      end: 17,
      surface: 'ubiquitous',
      lemma: 'ubiquitous',
      shortZh: '无所不在的',
      level: 7,
      frq: 25000,
      kind: GlossKind.regular,
    );

    final placed = resolveNonOverlappingGlosses(
      maxWidth: 300,
      candidates: const <RawGlossCandidateBox>[
        RawGlossCandidateBox(
          gloss: lowerPrio,
          wordLeft: 0,
          wordRight: 30,
          lineTop: 10,
          lineBottom: 30,
          glossWidth: 66,
        ),
        RawGlossCandidateBox(
          gloss: higherPrio,
          wordLeft: 34,
          wordRight: 95,
          lineTop: 10,
          lineBottom: 30,
          glossWidth: 55,
        ),
      ],
    );

    // Colliding pair on same line keeps only higher-priority GRE gloss
    expect(placed, hasLength(1));
    expect(placed.single.gloss.lemma, 'ubiquitous');
    expect(placed.single.glossLeft, greaterThanOrEqualTo(0));
    expect(placed.single.glossRight, lessThanOrEqualTo(300));
  });

  test('onboardingPreviewParagraph produces strictly distinct 1 -> 2 -> 4 glosses across all user levels', () {
    for (final opt in onboardingGoalOptions) {
      final low = selectGlosses(
        paragraph: onboardingPreviewParagraph,
        userLevel: opt.level,
        density: GlossDensity.low,
        knownLemmas: const <String>{},
        vocabLemmas: const <String>{},
        lexicon: realLexicon,
      );
      final med = selectGlosses(
        paragraph: onboardingPreviewParagraph,
        userLevel: opt.level,
        density: GlossDensity.medium,
        knownLemmas: const <String>{},
        vocabLemmas: const <String>{},
        lexicon: realLexicon,
      );
      final high = selectGlosses(
        paragraph: onboardingPreviewParagraph,
        userLevel: opt.level,
        density: GlossDensity.high,
        knownLemmas: const <String>{},
        vocabLemmas: const <String>{},
        lexicon: realLexicon,
      );
      expect(low, hasLength(1), reason: 'low density for ${opt.label}');
      expect(med, hasLength(2), reason: 'medium density for ${opt.label}');
      expect(high, hasLength(4), reason: 'high density for ${opt.label}');
    }
  });

  test(
    'L3 same-paragraph 5 profiles (初读/手动认识/跨日复查/答错/重学): reversible, explainable, density-controlled, offline, and shared with PDF overlays',
    () async {
      // Same paragraph containing:
      // - repeated high-level word `ubiquitous` (level > 4)
      // - high-level words `epistemological`, `rudimentary`, `meticulous` (level > 4)
      // - within-level words `significant`, `abandon` (level <= 4)
      const sampleParagraph =
          'The significant method evaluated ubiquitous hypotheses while '
          'abandoning rudimentary assumptions across meticulous experiments '
          'with ubiquitous patterns.';

      final sigEntry = realLexicon.lookup('significant')!;
      final abandonEntry = realLexicon.lookup('abandon')!;
      final ubiqEntry = realLexicon.lookup('ubiquitous')!;
      expect(sigEntry.level, lessThanOrEqualTo(4));
      expect(abandonEntry.level, lessThanOrEqualTo(4));
      expect(ubiqEntry.level, greaterThan(4));

      const adaptivePrefs = ReadingPrefs(
        userLevel: 4,
        glossDensity: GlossDensity.low,
        glossEnabled: true,
        adaptiveGlossEnabled: true,
      );

      // 1. 初读 (First read, no profile): strictly within maxRegular=1 for 16 tokens @ low density (18 words/gloss -> 1),
      // only above-level words eligible, never repeats `ubiquitous` twice even at high density.
      final firstReadLow = selectGlosses(
        paragraph: sampleParagraph,
        userLevel: 4,
        density: GlossDensity.low,
        adaptiveEnabled: true,
        knownLemmas: const <String>{},
        vocabLemmas: const <String>{},
        lexicon: realLexicon,
      );
      expect(firstReadLow, hasLength(1));
      expect(firstReadLow.single.kind, GlossKind.regular);
      expect(firstReadLow.single.level, greaterThan(4));

      final firstReadHigh = selectGlosses(
        paragraph: sampleParagraph,
        userLevel: 4,
        density: GlossDensity.high,
        adaptiveEnabled: true,
        knownLemmas: const <String>{},
        vocabLemmas: const <String>{},
        lexicon: realLexicon,
      );
      expect(
        firstReadHigh.where((g) => g.lemma == 'ubiquitous'),
        hasLength(1),
        reason: 'Same lemma must never be annotated twice in one paragraph',
      );
      expect(firstReadHigh.any((g) => g.lemma == 'significant'), isFalse);

      // 2. 手动认识 (Manual Known): hides top word, refills budget cleanly, explanation avoids claiming all senses mastered.
      final topFirstLemma = firstReadLow.single.lemma;
      final manualKnown = selectGlosses(
        paragraph: sampleParagraph,
        userLevel: 4,
        density: GlossDensity.low,
        adaptiveEnabled: true,
        knownLemmas: <String>{topFirstLemma},
        vocabLemmas: const <String>{},
        lexicon: realLexicon,
      );
      expect(manualKnown, hasLength(1));
      expect(manualKnown.single.lemma, isNot(topFirstLemma));

      final manualKnownExp = explainWordProfileAndGloss(
        profile: null,
        isKnownOrMastered: true,
        isLearningInVocab: false,
        wordLevel: ubiqEntry.level,
        prefs: adaptivePrefs,
      );
      expect(manualKnownExp.glossReason, contains('不再自动标提示'));
      expect(manualKnownExp.glossReason.contains('所有义项'), isFalse);

      // 3. 跨日复查 (>=2 distinct study days within 14d): promotes within-level `significant`,
      // replaces lower-priority syllabus gloss while preserving maxRegular=1; reversible when adaptiveEnabled=false!
      final crossDaySignals = <String, AdaptiveWordSignal>{
        'significant': const AdaptiveWordSignal(
          lemma: 'significant',
          lookupDays14d: 2,
          stateSource: VocabStateSource.manual,
        ),
      };
      final crossDayOn = selectGlosses(
        paragraph: sampleParagraph,
        userLevel: 4,
        density: GlossDensity.low,
        adaptiveEnabled: true,
        knownLemmas: const <String>{},
        vocabLemmas: const <String>{},
        lexicon: realLexicon,
        profileSignals: crossDaySignals,
      );
      expect(crossDayOn, hasLength(1), reason: 'Density budget preserved');
      expect(crossDayOn.single.lemma, 'significant');
      expect(crossDayOn.single.kind, GlossKind.regular);

      final crossDayReverted = selectGlosses(
        paragraph: sampleParagraph,
        userLevel: 4,
        density: GlossDensity.low,
        adaptiveEnabled: false,
        knownLemmas: const <String>{},
        vocabLemmas: const <String>{},
        lexicon: realLexicon,
        profileSignals: crossDaySignals,
      );
      expect(crossDayReverted, hasLength(1));
      expect(crossDayReverted.single.lemma, topFirstLemma);

      // 4. 答错 (First-attempt lapse on `学习中` word `abandon`):
      // Upgrades dotted `revisit` underline into `regular` short gloss counted inside maxRegular=1,
      // NEVER stacking both `regular` and `revisit` on `abandon`.
      final lapseSignals = <String, AdaptiveWordSignal>{
        'abandon': const AdaptiveWordSignal(
          lemma: 'abandon',
          recentFirstAttemptLapses: 1,
          lastReviewOutcome: VocabReviewOutcome.forgot,
        ),
      };
      final lapsedLearning = selectGlosses(
        paragraph: sampleParagraph,
        userLevel: 4,
        density: GlossDensity.low,
        adaptiveEnabled: true,
        knownLemmas: const <String>{},
        vocabLemmas: const <String>{'abandon'},
        lexicon: realLexicon,
        profileSignals: lapseSignals,
      );
      expect(
        lapsedLearning.where((g) => g.kind == GlossKind.regular),
        hasLength(1),
        reason: 'Upgraded learning word counts toward maxRegular density cap',
      );
      expect(lapsedLearning.where((g) => g.lemma == 'abandon'), hasLength(1));
      expect(lapsedLearning.single.kind, GlossKind.regular);

      // Steadily remembered learning word (`repetitions >= 2`) gradually reduces repeated chapter underlines
      final steadySignals = <String, AdaptiveWordSignal>{
        'abandon': const AdaptiveWordSignal(
          lemma: 'abandon',
          repetitions: 3,
          lastReviewOutcome: VocabReviewOutcome.remembered,
        ),
      };
      final steadyChapterSeen = <String>{};
      final steadyPara1 = selectGlosses(
        paragraph: sampleParagraph,
        userLevel: 4,
        density: GlossDensity.low,
        adaptiveEnabled: true,
        knownLemmas: const <String>{},
        vocabLemmas: const <String>{'abandon'},
        lexicon: realLexicon,
        chapterSeenLemmas: steadyChapterSeen,
        profileSignals: steadySignals,
      );
      expect(
        steadyPara1.where((g) => g.lemma == 'abandon' && g.kind == GlossKind.revisit),
        hasLength(1),
      );
      final steadyPara2 = selectGlosses(
        paragraph: 'Researchers abandoned outdated models.',
        userLevel: 4,
        density: GlossDensity.low,
        adaptiveEnabled: true,
        knownLemmas: const <String>{},
        vocabLemmas: const <String>{'abandon'},
        lexicon: realLexicon,
        chapterSeenLemmas: steadyChapterSeen,
        profileSignals: steadySignals,
      );
      expect(steadyPara2.where((g) => g.lemma == 'abandon'), isEmpty);

      // 5. 重学 (Relearn from Mastered): restores revisit prompt immediately
      final relearned = selectGlosses(
        paragraph: sampleParagraph,
        userLevel: 4,
        density: GlossDensity.low,
        adaptiveEnabled: true,
        knownLemmas: const <String>{},
        vocabLemmas: <String>{topFirstLemma},
        lexicon: realLexicon,
      );
      expect(
        relearned.any((g) => g.lemma == topFirstLemma && g.kind == GlossKind.revisit),
        isTrue,
      );
      expect(
        relearned.where((g) => g.lemma == topFirstLemma),
        hasLength(1),
        reason: 'Never stacks revisit and regular on the same word',
      );

      // Shared Candidate Ranking Parity with PdfPageGlossController
      final fakeImporter = _FakeL3PdfImporter(sampleParagraph);
      final pdfCtrl = PdfPageGlossController(
        pdfPath: '/tmp/l3_parity.pdf',
        pdfImporter: fakeImporter,
        fallbackParagraphs: const [],
      );
      await pdfCtrl.initDocumentSizes();
      await pdfCtrl.ensurePageLoaded(0, onUpdated: () {});
      await Future<void>.delayed(const Duration(milliseconds: 10));

      final pdfCrossDay = pdfCtrl.buildOverlaysForPage(
        pageIndex: 0,
        userLevel: 4,
        density: GlossDensity.low,
        glossEnabled: true,
        adaptiveEnabled: true,
        knownLemmas: const <String>{},
        vocabLemmas: const <String>{},
        lexicon: realLexicon,
        profileSignals: crossDaySignals,
      );
      expect(
        pdfCrossDay.map((o) => (o.lemma, o.kind)).toList(),
        crossDayOn.map((g) => (g.lemma, g.kind)).toList(),
      );
      pdfCtrl.dispose();
    },
  );
}

class _FakeL3PdfImporter extends PdfImporter {
  _FakeL3PdfImporter(this.sampleText);

  final String sampleText;

  @override
  Future<List<PdfPageDimension>> getDocumentPageSizes(String path) async =>
      const <PdfPageDimension>[PdfPageDimension(width: 600, height: 800)];

  @override
  Future<PdfPageLayoutData> extractPageLayout({
    required String path,
    required int pageIndex,
    String languageCode = 'en',
  }) async {
    final rawTokens = sampleText
        .split(RegExp(r'\s+'))
        .map((w) => w.replaceAll(RegExp(r'[^A-Za-z-]'), ''))
        .where((w) => w.isNotEmpty)
        .toList();
    return PdfPageLayoutData(
      pageIndex: pageIndex,
      pageText: sampleText,
      words: <PdfWordBox>[
        for (var i = 0; i < rawTokens.length; i++)
          PdfWordBox(
            surface: rawTokens[i],
            x: (i % 6) * 0.15,
            y: (i ~/ 6) * 0.08,
            w: 0.12,
            h: 0.03,
            clearanceAbove: 0.025,
            charStart: 0,
            charEnd: rawTokens[i].length,
          ),
      ],
    );
  }
}
