import 'dart:ui' show Offset, Rect, Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/features/importer/domain/pdf_page_layout.dart';
import 'package:lingfer/features/importer/domain/pdf_xy_cut.dart';
import 'package:lingfer/features/reader/domain/pdf_crop_ocr_helper.dart';
import 'package:lingfer/features/reader/domain/pdf_selection_state.dart';

List<RawPdfWord> _makeLine({
  required double startX,
  required double y,
  required List<String> tokens,
  double w = 0.06,
  double h = 0.012,
  double gap = 0.01,
  String lastTrailingPunct = '',
}) {
  final out = <RawPdfWord>[];
  for (var i = 0; i < tokens.length; i++) {
    out.add(
      RawPdfWord(
        surface: tokens[i],
        x: startX + i * (w + gap),
        y: y,
        w: w,
        h: h,
        trailingPunct: i == tokens.length - 1 ? lastTrailingPunct : '',
      ),
    );
  }
  return out;
}

List<RawPdfWord> _buildStandardTwoColumnWords({bool rightContinuesLeft = false}) {
  return <RawPdfWord>[
    // Left column (x = 0.08..0.42), 3 lines
    ..._makeLine(
      startX: 0.11, // indented first line
      y: 0.20,
      tokens: const <String>['alpha', 'beta', 'gamma', 'delta', 'eps'],
    ),
    ..._makeLine(
      startX: 0.08,
      y: 0.22,
      tokens: const <String>['zeta', 'eta', 'theta', 'iota', 'kappa'],
      lastTrailingPunct: rightContinuesLeft ? '' : '.',
    ),
    if (rightContinuesLeft)
      ..._makeLine(
        startX: 0.08,
        y: 0.24,
        tokens: const <String>['lambda', 'mu', 'nu', 'xi', 'omicron'],
      ),
    // Right column (x = 0.54..0.88)
    ..._makeLine(
      startX: rightContinuesLeft ? 0.54 : 0.57, // unindented if continuation!
      y: 0.20,
      tokens: const <String>['one', 'two', 'three', 'four', 'five'],
    ),
    ..._makeLine(
      startX: 0.54,
      y: 0.22,
      tokens: const <String>['six', 'seven', 'eight', 'nine', 'ten'],
      lastTrailingPunct: '.',
    ),
  ];
}

void main() {
  test('P0-5g Case A: Pure two-column body splits into two columns without cross-column bleed', () {
    final layout = PdfXyCutAnalyzer.analyze(
      pageIndex: 0,
      rawWords: _buildStandardTwoColumnWords(),
    );
    final cols = layout.words.map((w) => w.columnIndex).toSet();
    expect(cols, equals(<int>{0, 1}));

    final alphaIdx = layout.words.indexWhere((w) => w.surface == 'alpha');
    final sel = layout.extractParagraphForWord(alphaIdx);
    expect(sel.text, contains('alpha'));
    expect(sel.text, contains('kappa.'));
    expect(sel.text, isNot(contains('one')));
  });

  test('P0-5g Case B: Bottom centered page number 12 is marked isPageFurniture and only final body paragraph triggers canStitchNext', () {
    final raw = <RawPdfWord>[
      ..._buildStandardTwoColumnWords(),
      ..._makeLine(startX: 0.48, y: 0.94, tokens: const <String>['12']),
    ];
    final layout = PdfXyCutAnalyzer.analyze(pageIndex: 0, rawWords: raw);
    final pageNumWord = layout.words.firstWhere((w) => w.surface == '12');
    expect(pageNumWord.isPageFurniture, isTrue);

    // Left column bottom continues into right column on the SAME page -> should NOT show next-page stitch!
    final alphaIdx = layout.words.indexWhere((w) => w.surface == 'alpha');
    final leftSel = layout.extractParagraphForWord(alphaIdx);
    final leftState = PdfPageSelectionState()..selectParagraph(leftSel);
    expect(
      leftState.canStitchNext(layout: layout, pageIndex: 0, totalPages: 3),
      isFalse,
    );

    // Right column bottom is the actual end of the page's body (before furniture '12') -> MUST trigger canStitchNext!
    final sixIdx = layout.words.indexWhere((w) => w.surface == 'six');
    final rightSel = layout.extractParagraphForWord(sixIdx);
    final rightState = PdfPageSelectionState()..selectParagraph(rightSel);
    expect(
      rightState.canStitchNext(layout: layout, pageIndex: 0, totalPages: 3),
      isTrue,
    );
  });

  test('P0-5g Case C: Top centered short running header (x 0.36..0.56) does NOT collapse two-column detection', () {
    final raw = <RawPdfWord>[
      // Short centered header straddling x=0.36..0.56 (width=0.20 < 0.54, does not cross 0.42 & 0.58 both!)
      ..._makeLine(
        startX: 0.36,
        y: 0.05,
        tokens: const <String>['IEEE', 'TRANS', '2026'],
      ),
      ..._buildStandardTwoColumnWords(),
    ];
    final layout = PdfXyCutAnalyzer.analyze(pageIndex: 0, rawWords: raw);
    final bodyCols = layout.words
        .where((w) => !w.isPageFurniture && w.surface != 'IEEE' && w.surface != 'TRANS' && w.surface != '2026')
        .map((w) => w.columnIndex)
        .toSet();
    expect(bodyCols.length, 2);

    final alphaIdx = layout.words.indexWhere((w) => w.surface == 'alpha');
    final sel = layout.extractParagraphForWord(alphaIdx);
    expect(sel.text, contains('alpha'));
    expect(sel.text, isNot(contains('one')));
    expect(sel.text, isNot(contains('six')));
  });

  test('P0-5g Case D: Interleaved cross-column orderedPageText (iOS PDFKit simulation) never contaminates left-column selection', () {
    const iosInterleavedText =
        'alpha beta gamma delta eps one two three four five\n'
        'zeta eta theta iota kappa. six seven eight nine ten.';
    final layout = PdfXyCutAnalyzer.analyze(
      pageIndex: 0,
      rawWords: _buildStandardTwoColumnWords(),
      orderedPageText: iosInterleavedText,
    );
    final alphaIdx = layout.words.indexWhere((w) => w.surface == 'alpha');
    final sel = layout.extractParagraphForWord(alphaIdx);
    expect(sel.text, contains('alpha'));
    expect(sel.text, contains('kappa.'));
    expect(sel.text, isNot(contains('one')));
    expect(sel.text, isNot(contains('six')));
  });

  test('P0-5g Case E: Next page with running header returns first body paragraph, NOT the header', () {
    final raw = <RawPdfWord>[
      ..._makeLine(
        startX: 0.10,
        y: 0.04,
        tokens: const <String>['Journal', 'of', 'Things', 'Vol'],
      ),
      ..._buildStandardTwoColumnWords(),
    ];
    final layout = PdfXyCutAnalyzer.analyze(pageIndex: 1, rawWords: raw);
    final head = layout.extractFirstBodyParagraph();
    expect(head, isNotNull);
    expect(head!.text, contains('alpha'));
    expect(head.text, isNot(contains('Journal')));
  });

  test('P0-5g Case F: Paragraph continuing from bottom of left column into unindented top of right column extracts across columns', () {
    final raw = _buildStandardTwoColumnWords(rightContinuesLeft: true);
    final layout = PdfXyCutAnalyzer.analyze(pageIndex: 0, rawWords: raw);
    final alphaIdx = layout.words.indexWhere((w) => w.surface == 'alpha');
    final sel = layout.extractParagraphForWord(alphaIdx);
    expect(sel.text, contains('alpha'));
    expect(sel.text, contains('omicron'));
    expect(sel.text, contains('one two three'));
    expect(sel.text, contains('ten.'));
  });

  test('P1-4: Marquee evaluateBoxSelection snaps full lines (>= 60% width) and drops accidental neighbor-column edges', () async {
    final layout = PdfXyCutAnalyzer.analyze(
      pageIndex: 0,
      rawWords: _buildStandardTwoColumnWords(),
    );
    // Box covers ~80% of left column (x=0.07..0.38) AND accidentally clips 1 word ('one'/'six', ~18% width) of right column (x=0.54..0.60)
    final res = await PdfCropOcrHelper.evaluateBoxSelection(
      normalizedRect: const Rect.fromLTRB(0.07, 0.18, 0.61, 0.25),
      layout: layout,
      pagePngBytes: null,
      forceOcr: false,
    );
    // Whole left-column lines are snapped (even 'eps' / 'kappa.' outside 0.38 if box ends at 0.38; here full left lines kept)
    // AND partial right-column edge ('one', 'six' < 60% width) is discarded!
    expect(res.text, contains('alpha beta gamma delta eps'));
    expect(res.text, contains('zeta eta theta iota kappa.'));
    expect(res.text, isNot(contains('one')));
    expect(res.text, isNot(contains('six')));
    expect(res.usedOcr, isFalse);
  });

  test('V2.6.1: Handle drag freely crosses mid-page spanning band into lower sub-column, and marquee exits on blank tap', () {
    final raw = <RawPdfWord>[
      ..._buildStandardTwoColumnWords(),
      // Spanning equation / subheading band splitting page into upper & lower columnIndex IDs
      ..._makeLine(
        startX: 0.12,
        y: 0.40,
        tokens: const <String>['Equation', 'Band', 'Spanning', 'Across', 'Columns', 'Here', 'Now', 'End'],
      ),
      // Lower left column below the spanning band
      ..._makeLine(
        startX: 0.08,
        y: 0.52,
        tokens: const <String>['lowerA', 'lowerB', 'lowerC', 'lowerD'],
        lastTrailingPunct: '.',
      ),
    ];
    final layout = PdfXyCutAnalyzer.analyze(pageIndex: 0, rawWords: raw);
    const pageSize = Size(600, 800);

    final alphaIdx = layout.words.indexWhere((w) => w.surface == 'alpha');
    final sel = layout.extractParagraphForWord(alphaIdx);
    final state = PdfPageSelectionState()..selectParagraph(sel);

    // Simulate dragging end handle straight down into lower-left column (x=0.22, y=0.525 + handle offset)
    state.dragKind = PdfActiveDragKind.endHandle;
    final moved = state.handlePointerMove(
      const Offset(600 * 0.22, 800 * 0.525 + 12.5),
      pageSize,
      layout,
    );
    expect(moved, isTrue);
    final lowerIdx = layout.words.indexWhere((w) => w.surface == 'lowerB');
    expect(state.rangeEnd, greaterThanOrEqualTo(lowerIdx));

    // Marquee cancel 1: entering marqueeArmed and tapping without dragging (< 14px) cancels immediately!
    state.enterMarqueeArmed();
    expect(state.locksOuterScroll, isTrue);
    expect(state.handlePointerDown(const Offset(200, 200), pageSize, layout), isTrue);
    final upTap = state.handlePointerUp(pageSize);
    expect(upTap.cancelledByTap, isTrue);
    expect(state.mode, PdfSelectMode.idle);
    expect(state.locksOuterScroll, isFalse);

    // Marquee cancel 2: once box exists, outer scroll is unlocked and tapping blank area returns false so onTapUp clears!
    state.enterMarqueeArmed();
    state.handlePointerDown(const Offset(60, 140), pageSize, layout);
    state.handlePointerMove(const Offset(280, 260), pageSize, layout);
    final upBox = state.handlePointerUp(pageSize);
    expect(upBox.needsEval, isTrue);
    expect(state.marqueeNorm, isNotNull);
    expect(state.locksOuterScroll, isFalse);
    // Tap far outside 4 corners (x=500, y=500) -> returns false (not captured by box)!
    expect(state.handlePointerDown(const Offset(500, 500), pageSize, layout), isFalse);

    // V2.6.2: CJK/Kana PDF tokens join without inter-character spaces while keeping spaces around Latin terms
    expect(
      joinPdfTokens(const <String>['深', '度', '学', '习', '与', 'Transformer', '架', '构。']),
      '深度学习与 Transformer 架构。',
    );
  });
}
