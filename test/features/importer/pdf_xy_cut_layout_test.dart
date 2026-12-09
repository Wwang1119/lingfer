import 'dart:ui' show Offset, Rect, Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/features/importer/domain/pdf_page_layout.dart';
import 'package:lingfer/features/importer/domain/pdf_xy_cut.dart';
import 'package:lingfer/features/reader/domain/pdf_continuous_zoom_controller.dart';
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

  test('V2.6.4 Fold5 Live Regression: IEEE Page 1 narrow gutter (0.024) + centered 3-col author block never drops lines 1-4 in marquee or long-press', () async {
    // Reproduces the exact Fold5 Page 1 layout of 邓若雪小论文终稿 (1):
    // - Centered middle author block at y=0.10 straddling x=0.38..0.60 (>=4 words, width < 0.48)
    // - Narrow IEEE 2-column gutter: left column ends at x=0.486, right column starts at x=0.510 (gap = 0.024 < old 0.032!)
    // - Left column 7-line Introduction paragraph (y=0.52..0.64), where lines 1-4 share exact Y with right column
    //   and line 6 sits opposite a right-column paragraph gap!
    List<RawPdfWord> ieeeRow(double startX, double y, List<String> words, {String trail = ''}) {
      return _makeLine(
        startX: startX,
        y: y,
        tokens: words,
        w: 0.058,
        h: 0.013,
        gap: 0.008,
        lastTrailingPunct: trail,
      );
    }

    final raw = <RawPdfWord>[
      // Centered 2nd author block in 3-column IEEE header
      ...ieeeRow(0.38, 0.10, const <String>['Faculty', 'of', 'Data', 'Science']),
      // Left column 7 lines (x=0.09..0.478; indented line 1 starts at 0.11..0.432)
      ...ieeeRow(0.11, 0.52, const <String>['Recent', 'advances', 'in', 'GANs', 'models']),
      ...ieeeRow(0.09, 0.54, const <String>['improved', 'realism', 'and', 'consistency', 'of', 'deep']),
      ...ieeeRow(0.09, 0.56, const <String>['synthetic', 'images.', 'While', 'this', 'progress', 'has']),
      ...ieeeRow(0.09, 0.58, const <String>['transformed', 'digital', 'content', 'creation,', 'it', 'also']),
      ...ieeeRow(0.09, 0.60, const <String>['introduced', 'serious', 'security', 'concerns,', 'such', 'as']),
      ...ieeeRow(0.09, 0.62, const <String>['dissemination,', 'deepfake', 'misuse,', 'and', 'manipu'], trail: '-'),
      ...ieeeRow(0.09, 0.64, const <String>['lation'], trail: '.'),
      // Right column at exact same Y on lines 1-4 (starting at x=0.500 -> narrow IEEE gap = 0.500 - 0.478 = 0.022!)
      ...ieeeRow(0.50, 0.52, const <String>['attackers', 'typically', 'lack', 'access', 'to', 'black']),
      ...ieeeRow(0.50, 0.54, const <String>['parameters', 'of', 'detector', 'making', 'existing', 'box']),
      ...ieeeRow(0.50, 0.56, const <String>['adversarial', 'methods', 'adapted', 'from', 'general', 'image']),
      ...ieeeRow(0.50, 0.58, const <String>['classification', 'frameworks', 'and', 'structural', 'limited', 'to'], trail: '.'),
      // Right column paragraph gap at y=0.60..0.62, resuming at y=0.64
      ...ieeeRow(0.52, 0.64, const <String>['To', 'overcome', 'these', 'shortcomings', 'we', 'propose']),
    ];

    final layout = PdfXyCutAnalyzer.analyze(pageIndex: 0, rawWords: raw);

    // 1. Marquee box over the 7-line left-column paragraph MUST keep all 7 lines (Recent ... manipulation.)!
    final boxRes = await PdfCropOcrHelper.evaluateBoxSelection(
      normalizedRect: const Rect.fromLTRB(0.07, 0.51, 0.495, 0.655),
      layout: layout,
      pagePngBytes: null,
    );
    expect(boxRes.text, startsWith('Recent advances in GANs'));
    expect(boxRes.text, contains('While this progress has transformed digital content'));
    expect(boxRes.text, contains('introduced serious security concerns'));
    expect(boxRes.text, endsWith('manipulation.'));
    expect(boxRes.text, isNot(contains('attackers')));

    // 2. Long-press paragraph extraction on 'Recent' ALSO keeps all 7 left-column lines without right-column bleed!
    final recentIdx = layout.words.indexWhere((w) => w.surface == 'Recent');
    final paraSel = layout.extractParagraphForWord(recentIdx);
    expect(paraSel.text, startsWith('Recent advances in GANs'));
    expect(paraSel.text, endsWith('manipulation.'));
    expect(paraSel.text, isNot(contains('attackers')));
  });

  test('V2.7.0: PdfContinuousZoomController scales all pages uniformly, shares horizontal column pan, and anchors focal point', () {
    final zoom = PdfContinuousZoomController();
    const dims = <PdfPageDimension>[
      PdfPageDimension(width: 600, height: 800),
      PdfPageDimension(width: 600, height: 800),
      PdfPageDimension(width: 600, height: 800),
    ];
    expect(zoom.ensureBaseGeometry(viewW: 416, viewH: 800, dims: dims), isTrue);
    expect(zoom.basePageWidth, 400.0);
    expect(zoom.baseHeights.length, 3);

    final h0 = zoom.baseHeights[0];
    expect(zoom.pageTopOffset(1, 1.0), closeTo(PdfContinuousZoomController.topPad + h0 + 6.0, 1e-6));

    // Double-tap right column (x = 320 in 400px page, y = 200) on Page 1 while scrolled to Page 1 top:
    final scroll0 = zoom.pageTopOffset(1, 1.0);
    final viewportFocalYBefore = (zoom.pageTopOffset(1, 1.0) + 200.0) - scroll0;
    final nextScroll = zoom.applyDoubleTap(
      pageIdx: 1,
      localInScaledPage: const Offset(320, 200),
      currentScrollOffset: scroll0,
    );

    // 1. Scale applies document-wide across Pages 0, 1, 2; inter-page seam remains crisp 6px!
    expect(zoom.scale, 2.0);
    expect(zoom.itemExtent(0), closeTo(h0 * 2.0 + 6.0, 1e-6));
    expect(zoom.itemExtent(1), closeTo(h0 * 2.0 + 6.0, 1e-6));
    expect(zoom.itemExtent(2), closeTo(h0 * 2.0, 1e-6));
    expect(
      zoom.pageTopOffset(2),
      closeTo(PdfContinuousZoomController.topPad + zoom.itemExtent(0)! + zoom.itemExtent(1)!, 1e-6),
    );

    // 2. Shared horizontal pan keeps right column visible and clamped within [viewW - scaledW, 0] = [-384, 0]
    expect(zoom.canPanHorizontally, isTrue);
    expect(zoom.panX, closeTo(-384.0, 1e-6));

    // 3. Vertical focal point on Page 1 stays anchored at the exact same screen Y!
    final viewportFocalYAfter = (zoom.pageTopOffset(1, 2.0) + 200.0 * 2.0) - nextScroll;
    expect(viewportFocalYAfter, closeTo(viewportFocalYBefore, 1e-6));

    // 4. Pinching further from 2.0x -> 2.6x keeps focal document coordinate anchored
    zoom.pinchBaseScale = zoom.scale;
    const pinchFocal = Offset(208, 320);
    final absDocYBefore = nextScroll + pinchFocal.dy;
    final pIdx = zoom.binarySearchPage(absDocYBefore);
    final unscaledY = (absDocYBefore - zoom.pageTopOffset(pIdx)) / zoom.scale;
    final unscaledX = (pinchFocal.dx - zoom.effectivePanX) / zoom.scale;

    final pinchScroll = zoom.applyPinchUpdate(
      gestureScale: 1.3,
      focal: pinchFocal,
      focalDelta: Offset.zero,
      currentScrollOffset: nextScroll,
    );
    expect(zoom.scale, closeTo(2.6, 1e-6));
    final screenYAfterPinch = zoom.pageTopOffset(pIdx) + unscaledY * zoom.scale - pinchScroll;
    final screenXAfterPinch = zoom.effectivePanX + unscaledX * zoom.scale;
    expect(screenYAfterPinch, closeTo(pinchFocal.dy, 1e-4));
    expect(screenXAfterPinch, closeTo(pinchFocal.dx, 1e-4));

    // 5. Double-tapping again resets whole document cleanly to 1.0x centered
    zoom.applyDoubleTap(
      pageIdx: 1,
      localInScaledPage: const Offset(400, 300),
      currentScrollOffset: pinchScroll,
    );
    expect(zoom.scale, 1.0);
    expect(zoom.panX, 0.0);
    expect(zoom.canPanHorizontally, isFalse);
  });
}
