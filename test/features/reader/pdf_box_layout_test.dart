import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/features/importer/domain/pdf_page_layout.dart';
import 'package:lingfer/features/reader/domain/pdf_crop_ocr_helper.dart';

PdfWordBox word(String value, double x, int line, [int column = 0]) =>
    PdfWordBox(
      surface: value,
      x: x,
      y: .2 + line * .08,
      w: .14,
      h: .04,
      clearanceAbove: .03,
      lineIndex: line,
      columnIndex: column,
    );

void main() {
  test(
    'box crossing two columns keeps reading order and exact numbers',
    () async {
      final layout = PdfPageLayoutData(
        pageIndex: 0,
        pageText: '',
        words: [
          word('Left', .06, 0),
          word('side', .21, 0),
          word('25', .06, 1),
          word('mg', .21, 1),
          word('Right', .56, 0, 1),
          word('side', .71, 0, 1),
          word('7', .56, 1, 1),
          word('mg', .71, 1, 1),
        ],
      );
      final result = await PdfCropOcrHelper.evaluateBoxSelection(
        normalizedRect: const Rect.fromLTWH(0, 0, 1, 1),
        layout: layout,
        pagePngBytes: null,
      );
      expect(result.usedOcr, isFalse);
      expect(result.text, 'Left side 25 mg Right side 7 mg');
      expect(result.text, layout.extractTextForRange(0, 7));
    },
  );

  test('line wraps preserve arithmetic, short words and CJK adjacency', () {
    expect(joinPdfLines('6 -\n3 = 3'), '6 - 3 = 3');
    expect(joinPdfLines('high - low'), 'high - low');
    expect(joinPdfLines('inter-\nnational'), 'international');
    expect(joinPdfLines('文字识\n别模型\n在移动端'), '文字识别模型在移动端');
    expect(joinPdfLines('あい\nうえお'), 'あいうえお');
    expect(joinPdfLines('water-\n\nfall'), 'water- fall');
    expect(textFromPdfBoxes([word('x-', .1, 0), word('3', .3, 0)]), 'x- 3');
  });

  test('tiny page has a valid capsule offset', () {
    expect(
      PdfCropOcrHelper.computeZoomedCapsuleTopOffset(
        pageSize: const Size(180, 68),
        zoomScale: 1,
        zoomTranslateY: 0,
        layout: null,
        rangeStart: null,
        marqueeNorm: const Rect.fromLTWH(.5, .2, .2, .2),
      ),
      8,
    );
  });
}
