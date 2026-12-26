import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/features/importer/data/pdf_importer.dart';
import 'package:lingfer/features/importer/domain/pdf_page_layout.dart';
import 'package:lingfer/features/importer/domain/pdf_xy_cut.dart';

RawPdfWord token(
  String word,
  double x, {
  double y = .25,
  double w = .07,
  double h = .013,
  String left = '',
  String right = '',
  double clearance = 0,
}) => RawPdfWord(
  surface: word,
  x: x,
  y: y,
  w: w,
  h: h,
  leadingPunct: left,
  trailingPunct: right,
  clearanceAbove: clearance,
);

PdfPageLayoutData page(List<RawPdfWord> words, [String? text]) =>
    PdfXyCutAnalyzer.analyze(
      pageIndex: 0,
      rawWords: words,
      orderedPageText: text,
    );

String slice(PdfPageLayoutData result, int i) {
  final w = result.words[i];
  return result.pageText.substring(w.charStart, w.charEnd);
}

List<PdfWordBox> align(String text, List<String> words) =>
    PdfXyCutAnalyzer.buildCharIndex(text, [
      for (final surface in words)
        PdfWordBox(
          surface: surface,
          x: .1,
          y: .2,
          w: .03,
          h: .02,
          clearanceAbove: 0,
        ),
    ]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('platform channel skips malformed entries independently', () async {
    const channel = MethodChannel('lingfer/test-pdf-mixed');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => {
        'pageText': 5,
        'words': [
          {'surface': 'first', 'x': .01, 'y': .2, 'w': .05, 'h': .02},
          {'surface': 42, 'x': .07, 'y': .2, 'w': .05, 'h': .02},
          {'surface': 'lost'},
          {
            'surface': 'last',
            'x': .08,
            'y': .2,
            'w': .05,
            'h': .02,
            'trailingPunct': '.',
            'clearanceAbove': false,
          },
        ],
      },
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final layout = await const PdfImporter(
      channel: channel,
      forceNativeChannelForTesting: true,
    ).extractPageLayout(path: 'synthetic.pdf', pageIndex: 13);
    expect(layout.pageIndex, 13);
    expect(layout.pageText, 'first last.');
    expect(layout.words.first.lineIndex, layout.words.last.lineIndex);
    expect(layout.words.last.clearanceAbove, 0);
  });
  test(
    'native boxes retain exact UTF-16 spans through punctuation and repeated text',
    () {
      final result = page([
        token('🪴', .1, left: '“', right: '”'),
        token('bank', .18, left: '(', right: ').'),
        token('bank', .26, right: '!'),
        token('深度', .34, left: '「'),
        token('学习', .42, right: '。」'),
        token('结束', .50, right: '。'),
      ]);
      for (var i = 0; i < result.words.length; i++) {
        expect(slice(result, i), result.words[i].surface);
      }
      expect(result.extractTextForRange(1, 1), '(bank).');
      expect(result.extractTextForRange(4, 3), '「深度学习。」');
      expect(result.extractSentenceForWord(3), '「深度学习。」');
      expect(result.extractSentenceForWord(5), '结束。');
    },
  );
  test('a missing box run cannot misalign a suffix or strand later words', () {
    final text =
        'The riverbank was wet. ${'unboxed ' * 120}The BANK transferred funds.';
    final out = align(text, ['bank', 'transferred', 'absent', 'funds']);
    expect(out[0].charStart, text.indexOf('BANK'));
    expect(out[1].charStart, text.indexOf('transferred'));
    expect(out[2].charStart, -1);
    expect(out[3].charEnd, text.length - 1);
  });
  test('legacy matches preserve original offsets through wrapped words', () {
    const text = 'İstanbul. Dispens-\r\ning with résumé. 深度学习。';
    final out = align(text, ['dispensing', 'with', 'résumé', '深度', '学习']);
    expect(out.map((w) => text.substring(w.charStart, w.charEnd)), [
      'Dispens-\r\ning',
      'with',
      'résumé',
      '深度',
      '学习',
    ]);
  });
  test('ambiguous sparse text leaves the context unresolved', () {
    const text = 'A river bank. A bank account.';
    expect(align(text, ['bank']).single.charStart, -1);
    expect(align(text, ['bank', 'bank']).map((w) => w.charStart), [
      text.indexOf('bank'),
      text.lastIndexOf('bank'),
    ]);
    expect(
      align('Checking mybank2 and banked deposits.', ['bank']).single.charStart,
      -1,
    );
  });
  test('sentence preserves decimal, initials and abbreviation boundaries', () {
    final sample = page([
      token('dose', .2),
    ], 'At trial. Dr. J. Smith gave a dose of 3.14 mg in Fig. 2. Another.');
    expect(
      sample.extractSentenceForWord(0),
      'Dr. J. Smith gave a dose of 3.14 mg in Fig. 2.',
    );
  });
  test(
    'interleaved alternate text never leaks the neighboring column into word lookup',
    () {
      final sample = page(
        [
          for (var i = 0; i < 5; i++) token('left$i', .06 + i * .08),
          for (var i = 0; i < 5; i++) token('right$i', .54 + i * .08),
          for (var i = 5; i < 10; i++)
            token('left$i', .06 + (i - 5) * .08, y: .269),
          for (var i = 5; i < 10; i++)
            token('right$i', .54 + (i - 5) * .08, y: .269),
        ],
        'left0 left1 left2 left3 left4 right0 right1 right2 right3 right4\nleft5 left6 left7 left8 left9 right5 right6 right7 right8 right9',
      );
      expect(sample.extractSentenceForWord(0), isNot(contains('right')));
      expect(sample.extractSentenceForWord(0), contains('left9'));
      expect(sample.extractSentenceForWord(19), isNot(contains('left')));
    },
  );
  test(
    'invalid rectangles do not perturb the remaining line or cause ghost targets',
    () {
      final sample = page([
        token('left', -.02),
        token('bad', .03, h: double.nan),
        token('center', .06, clearance: double.infinity),
        token('bad', double.infinity),
        token('bad', .2, w: 0),
        token('bad', .2, y: -.1),
        token('  ', .2),
        token('bad', 1.2),
        token('right', .96),
      ]);
      expect(sample.words.map((w) => w.surface), ['left', 'center', 'right']);
      for (final w in sample.words) {
        expect(w.x, greaterThanOrEqualTo(0));
        expect(w.x + w.w, lessThanOrEqualTo(1));
        expect(w.clearanceAbove.isFinite, isTrue);
      }
    },
  );
  test('shuffled baselines and exact ties retain stable rows and columns', () {
    final raw = [
      for (var line = 0; line < 30; line++)
        for (var col = 0; col < 9; col++)
          token(
            '$line-$col',
            .1 + .08 * col,
            y: .13 + .022 * line + .002 * (col % 3),
          ),
      token('z', .1, y: .13),
      token('a', .1, y: .13),
    ];
    final expected = page(raw).pageText;
    for (var i = 0; i < 25; i++) {
      raw.shuffle(Random(i));
      expect(page(raw).pageText, expected);
    }
  });
  test(
    'dense page uses the source boxes even beyond long punctuation runs',
    () {
      final sample = page([
        for (var i = 0; i < 3000; i++)
          token(
            'w$i',
            .05 + (i % 30) * .03,
            w: .026,
            h: .005,
            y: .1 + (i ~/ 30) * .0075,
            left: i == 33 ? '…' * 400 : '',
          ),
      ]);
      expect(sample.words, hasLength(3000));
      for (var i = 0; i < sample.words.length; i++) {
        expect(slice(sample, i), sample.words[i].surface);
      }
    },
  );
}
