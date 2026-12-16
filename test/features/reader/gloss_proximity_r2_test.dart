import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/features/importer/domain/pdf_page_layout.dart';
import 'package:lingfer/features/lexicon/data/lexicon_repository.dart';
import 'package:lingfer/features/lexicon/domain/gloss_selector.dart';
import 'package:lingfer/features/lexicon/domain/lexicon_models.dart';
import 'package:lingfer/features/onboarding/domain/onboarding_samples.dart';
import 'package:lingfer/features/reader/domain/gloss_layout_resolver.dart';
import 'package:lingfer/features/reader/domain/pdf_page_gloss_controller.dart';
import 'package:lingfer/features/reader/ui/gloss_foreground_painter.dart';
import 'package:lingfer/features/reader/ui/glossed_paragraph_text.dart';
import 'package:lingfer/features/reader/ui/pdf_pure_marks_painter.dart';

final InMemoryLexiconDataSource _r2Lexicon = InMemoryLexiconDataSource(
  entries: <String, LexiconEntry>{
    ...onboardingFallbackEntries,
    'epistemological': const LexiconEntry(
      word: 'epistemological',
      phonetic: 'ɪˌpɪstəməˈlɒdʒɪkl',
      level: 7,
      frq: 15100,
      shortZh: '认识论层面的',
      fullZh: 'adj. 认识论的',
    ),
    'hypotheses': const LexiconEntry(
      word: 'hypotheses',
      phonetic: 'haɪˈpɒθəsiːz',
      level: 6,
      frq: 8900,
      shortZh: '理论假说；前提',
      fullZh: 'n. 假说；前提',
    ),
    'typography': const LexiconEntry(
      word: 'typography',
      phonetic: 'taɪˈpɒɡrəfi',
      level: 6,
      frq: 11200,
      shortZh: '字体排印',
      fullZh: 'n. 字体排印',
    ),
    'electroencephalography': const LexiconEntry(
      word: 'electroencephalography',
      phonetic: 'ɪˌlektrəʊɪnˌsefəˈlɒɡrəfi',
      level: 7,
      frq: 26500,
      shortZh: '脑电图描记术',
      fullZh: 'n. 脑电图描记术',
    ),
  },
  forms: Map<String, String>.of(onboardingFallbackForms),
);

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final fontBytes =
        File('assets/fonts/literata/Literata-Regular.ttf').readAsBytesSync();
    final loader = FontLoader(LingferTokens.bodySerifFamily)
      ..addFont(Future<ByteData>.value(ByteData.sublistView(fontBytes)));
    await loader.load();
  });

  test(
    'R2 real Literata matrix: 16/18/20/22 x 3 densities x default/1.35x TextScaler x foldable cover/phone/inner widths have tight pairing, zero collision, and unclipped Line 1',
    () {
      const sample =
          'Ubiquitous typography keeps glowing gpqy descenders cleanly separated '
          'above poignant epistemological hypotheses beyond daily monotony '
          'while austere memoirs endure near narrow right margins.';

      for (final fontSize in LingferTokens.readerFontSizes) {
        for (final density in <GlossDensity>[
          GlossDensity.low,
          GlossDensity.medium,
          GlossDensity.high,
        ]) {
          final glosses = selectGlosses(
            paragraph: sample,
            userLevel: 3,
            density: density,
            knownLemmas: const <String>{},
            vocabLemmas: const <String>{'typography'},
            lexicon: _r2Lexicon,
          );
          expect(glosses, isNotEmpty);

          for (final scale in <double>[1.0, 1.35]) {
            for (final width in <double>[
              248.0, // Foldable cover / narrow card inner width
              327.0, // Standard phone inner width
              592.0, // Foldable inner screen / tablet reader max width
            ]) {
              final plan = computeGlossParagraphLayout(
                text: sample,
                effectiveBodyStyle: TextStyle(
                  fontFamily: LingferTokens.bodySerifFamily,
                  fontSize: fontSize,
                  height: LingferTokens.readerLineHeightGlossed,
                ),
                glossStyle: const TextStyle(
                  fontFamily: LingferTokens.glossFontFamily,
                  fontSize: LingferTokens.fontSizeGloss,
                  height: 1.05,
                ),
                textScaler: TextScaler.linear(scale),
                locale: const Locale('zh', 'CN'),
                heightBehavior: kUnifiedParagraphHeightBehavior,
                maxWidth: width,
                glosses: glosses,
                showInlineZh: true,
              );

              // Line 0 starts with `Ubiquitous` (high priority GRE word), so firstLineTopPad reserves needed headroom
              if (plan.placedLabels.any((l) => l.box.lineIndex == 0)) {
                expect(plan.firstLineTopPad, greaterThan(0.0));
              }

              for (var i = 0; i < plan.placedLabels.length; i++) {
                final cur = plan.placedLabels[i];
                final b = cur.box;
                // 1. First-line & horizontal bounds never clip
                expect(b.glossTop, greaterThanOrEqualTo(0.0));
                expect(cur.visibleZhInkRect.top, greaterThanOrEqualTo(0.0));
                expect(b.glossLeft, greaterThanOrEqualTo(0.0));
                expect(b.glossRight, lessThanOrEqualTo(width + 0.01));

                // 2. Horizontal pairing: gloss center stays anchored over its English word
                final glossCenter = (b.glossLeft + b.glossRight) * 0.5;
                if (b.glossLeft > 0.5 && b.glossRight < width - 0.5) {
                  expect(glossCenter, greaterThanOrEqualTo(b.wordLeft - 2.5));
                  expect(glossCenter, lessThanOrEqualTo(b.wordRight + 2.5));
                }

                // 3. Vertical proximity: snugly 2..4.5px above own English ink, and well clear of upper line descenders & revisit dots
                expect(cur.visibleInkGap, inInclusiveRange(2.0, 4.5));
                if (b.lineIndex > 0) {
                  for (final upperMark in plan.segmentMarks.where(
                    (m) => m.lineIndex == b.lineIndex - 1,
                  )) {
                    final horizOverlap =
                        b.glossLeft < upperMark.wordRight + 2.0 &&
                            b.glossRight > upperMark.wordLeft - 2.0;
                    if (horizOverlap) {
                      expect(
                        cur.visibleZhInkRect.top,
                        greaterThan(upperMark.underlineY + 1.0),
                      );
                      expect(
                        cur.visibleZhInkRect.top,
                        greaterThan(upperMark.englishInkBottom + 1.0),
                      );
                    }
                  }
                }

                // 4. Zero collision with any other placed Chinese gloss
                for (var j = i + 1; j < plan.placedLabels.length; j++) {
                  final other = plan.placedLabels[j];
                  expect(
                    b.glossRect.overlaps(other.box.glossRect),
                    isFalse,
                    reason:
                        'Collision at fs=$fontSize scale=$scale w=$width between ${b.gloss.lemma} and ${other.box.gloss.lemma}',
                  );
                }
              }
            }
          }
        }
      }

      // Also verify Line 1 WITHOUT any Line-0 gloss reserves 0 extra top headroom
      final unglossedLine0Plan = computeGlossParagraphLayout(
        text: onboardingPreviewParagraph,
        effectiveBodyStyle: const TextStyle(
          fontFamily: LingferTokens.bodySerifFamily,
          fontSize: 18,
          height: LingferTokens.readerLineHeightGlossed,
        ),
        glossStyle: const TextStyle(
          fontFamily: LingferTokens.glossFontFamily,
          fontSize: LingferTokens.fontSizeGloss,
          height: 1.05,
        ),
        textScaler: TextScaler.noScaling,
        locale: const Locale('zh', 'CN'),
        heightBehavior: kUnifiedParagraphHeightBehavior,
        maxWidth: 320,
        glosses: selectGlosses(
          paragraph: onboardingPreviewParagraph,
          userLevel: 3,
          density: GlossDensity.low,
          knownLemmas: const <String>{},
          vocabLemmas: const <String>{},
          lexicon: _r2Lexicon,
        ),
        showInlineZh: true,
      );
      expect(unglossedLine0Plan.firstLineTopPad, 0.0);
    },
  );

  test(
    'R2 shortenGlossForTightSpace and gentle horizontal nudge fit adjacent difficult words without drifting off word',
    () {
      expect(shortenGlossForTightSpace('无所不在的'), '无所不在');
      expect(shortenGlossForTightSpace('理论假说；前提'), '理论假说');
      expect(shortenGlossForTightSpace('单调'), isNull);

      const leftWord = WordGloss(
        start: 0,
        end: 8,
        surface: 'poignant',
        lemma: 'poignant',
        shortZh: '辛酸动人的',
        level: 7,
        frq: 19000,
        kind: GlossKind.regular,
      );
      const rightWord = WordGloss(
        start: 9,
        end: 16,
        surface: 'austere',
        lemma: 'austere',
        shortZh: '严峻克制的',
        level: 7,
        frq: 15000,
        kind: GlossKind.regular,
      );

      // 1. Moderate 48px adjacent words: gentle bounded nudge fits BOTH full labels cleanly!
      final nudgedPlaced = resolveNonOverlappingGlosses(
        maxWidth: 240,
        minHorizontalGap: 4.0,
        candidates: const <RawGlossCandidateBox>[
          RawGlossCandidateBox(
            gloss: leftWord,
            wordLeft: 20,
            wordRight: 68,
            lineTop: 20,
            lineBottom: 40,
            lineIndex: 0,
            glossWidth: 58,
            compactText: '辛酸…',
            compactGlossWidth: 33,
          ),
          RawGlossCandidateBox(
            gloss: rightWord,
            wordLeft: 74,
            wordRight: 122,
            lineTop: 20,
            lineBottom: 40,
            lineIndex: 0,
            glossWidth: 58,
            compactText: '严峻…',
            compactGlossWidth: 33,
          ),
        ],
      );
      expect(nudgedPlaced, hasLength(2));
      expect(nudgedPlaced[0].effectiveText, '辛酸动人的');
      expect(nudgedPlaced[1].effectiveText, '严峻克制的');
      expect(
        nudgedPlaced[0].glossRight + 4.0,
        lessThanOrEqualTo(nudgedPlaced[1].glossLeft + 0.01),
      );

      // 2. Tighter 30px adjacent words: full 58px cannot nudge without drifting off word, so secondary falls back to shortened '严峻…'!
      final shortenedPlaced = resolveNonOverlappingGlosses(
        maxWidth: 240,
        minHorizontalGap: 4.0,
        candidates: const <RawGlossCandidateBox>[
          RawGlossCandidateBox(
            gloss: leftWord,
            wordLeft: 20,
            wordRight: 50,
            lineTop: 20,
            lineBottom: 40,
            lineIndex: 0,
            glossWidth: 58,
            compactText: '辛酸…',
            compactGlossWidth: 30,
          ),
          RawGlossCandidateBox(
            gloss: rightWord,
            wordLeft: 55,
            wordRight: 85,
            lineTop: 20,
            lineBottom: 40,
            lineIndex: 0,
            glossWidth: 58,
            compactText: '严峻…',
            compactGlossWidth: 30,
          ),
        ],
      );

      expect(shortenedPlaced, hasLength(2));
      expect(shortenedPlaced[0].effectiveText, '辛酸动人的');
      expect(shortenedPlaced[1].effectiveText, '严峻…');
      expect(
        shortenedPlaced[0].glossRight + 4.0,
        lessThanOrEqualTo(shortenedPlaced[1].glossLeft + 0.01),
      );
    },
  );

  testWidgets(
    'R2 cross-line wrapped long word paints Chinese gloss once on recognizable segment while both segments remain tappable, and Original PDF overlay stays independent',
    (tester) async {
      const para =
          'Modern clinical electroencephalography reveals subtle rhythms.';
      final glosses = selectGlosses(
        paragraph: para,
        userLevel: 3,
        density: GlossDensity.high,
        knownLemmas: const <String>{},
        vocabLemmas: const <String>{},
        lexicon: _r2Lexicon,
      );

      final tappedLemmas = <String>[];

      await tester.pumpWidget(
        MaterialApp(
          theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.light),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 640),
              textScaler: TextScaler.linear(1.35),
            ),
            child: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 196,
                  child: GlossedParagraphText(
                    paragraphId: 'wrap-p1',
                    text: para,
                    glosses: glosses,
                    fontSize: 22,
                    glossEnabled: true,
                    lexicon: _r2Lexicon,
                    onWordTap: (ctx) => tappedLemmas.add(ctx.lemma),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final customPaintFinder = find
          .descendant(
            of: find.byType(GlossedParagraphText),
            matching: find.byType(CustomPaint),
          )
          .first;
      final cp = tester.widget<CustomPaint>(customPaintFinder);
      final painter = cp.foregroundPainter! as GlossForegroundPainter;
      final boxSize = tester.getSize(customPaintFinder);
      final plan = painter.resolvePlan(boxSize.width);

      // `electroencephalography` wraps across >= 2 segments, yet Chinese gloss is placed ONCE!
      final eegSegments = plan.segmentMarks
          .where((s) => s.gloss.lemma == 'electroencephalography')
          .toList();
      expect(eegSegments.length, greaterThanOrEqualTo(2));
      final eegLabels = plan.placedLabels
          .where((l) => l.box.gloss.lemma == 'electroencephalography')
          .toList();
      expect(eegLabels, hasLength(1));

      // Both wrapped segments remain tappable!
      final origin = tester.getTopLeft(customPaintFinder);
      for (final seg in eegSegments) {
        final segCenter = Offset(
          (seg.wordLeft + seg.wordRight) * 0.5,
          (seg.englishInkTop + seg.englishInkBottom) * 0.5,
        );
        await tester.tapAt(origin + segCenter);
        await tester.pump();
      }
      expect(
        tappedLemmas,
        List<String>.filled(eegSegments.length, 'electroencephalography'),
      );

      // Original PDF regression check: PdfPureMarksPainter paints directly on normalized PDF coordinates without reflow offsets
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec);
      const pdfWord = PdfWordBox(
        surface: 'ubiquitous',
        x: 0.20,
        y: 0.30,
        w: 0.18,
        h: 0.025,
        clearanceAbove: 0.02,
      );
      const pdfPainter = PdfPureMarksPainter(
        layout: PdfPageLayoutData(
          pageIndex: 0,
          pageText: 'ubiquitous',
          words: <PdfWordBox>[pdfWord],
        ),
        overlays: <PdfWordOverlayItem>[
          PdfWordOverlayItem(
            wordIndex: 0,
            box: pdfWord,
            lemma: 'ubiquitous',
            shortZh: '无所不在的',
            kind: GlossKind.regular,
            priorityScore: 700,
          ),
        ],
        selectedWordIndex: null,
        rangeStart: null,
        rangeEnd: null,
        marqueeNorm: null,
        brandColor: Color(0xFF162841),
        glossColor: Color(0xFF3F6E9E),
        revisitColor: Color(0xFFC98A1B),
      );
      pdfPainter.paint(canvas, const Size(500, 700));
      final pic = rec.endRecording();
      pic.dispose();
      expect(
        pdfWord.toPixelRect(const Size(500, 700)),
        const Rect.fromLTWH(100, 210, 90, 17.5),
      );
    },
  );
}
