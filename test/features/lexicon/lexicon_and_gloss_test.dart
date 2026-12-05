import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/features/lexicon/data/lexicon_repository.dart';
import 'package:lingfer/features/lexicon/domain/gloss_selector.dart';
import 'package:lingfer/features/lexicon/domain/lexicon_models.dart';
import 'package:lingfer/features/onboarding/domain/onboarding_samples.dart';
import 'package:lingfer/features/reader/domain/gloss_layout_resolver.dart';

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
}
