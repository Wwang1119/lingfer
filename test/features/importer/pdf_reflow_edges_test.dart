import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/features/importer/domain/pdf_reflow_engine.dart';

void main() {
  test(
    'pages with only cleaned running matter never become instructional text',
    () {
      for (final pages in [
        ['Page 1 of 3', '- 2 -', '[3]'],
        [
          'Proceedings of the Annual Meeting\n1',
          'Proceedings of the Annual Meeting\n2',
          'Proceedings of the Annual Meeting\n3',
        ],
        ['', '\n', '\r\n'],
      ]) {
        final parsed = PdfReflowEngine.reflowPages(
          rawPages: pages,
          fallbackTitle: 'sample',
        );
        expect(parsed.chapters.single.paragraphs, ['', '', '']);
        expect(parsed.chapters.single.sourcePdfPages, [0, 1, 2]);
      }
    },
  );
  test(
    'distinct counts, repeated body sentences and single-line pages survive header removal',
    () {
      final doc = PdfReflowEngine.reflowPages(
        rawPages: [
          for (final n in [14, 21, 39])
            'Patients retained $n\n\nNo increase was observed.',
          'No increase was observed.',
          'No increase was observed.',
        ],
        fallbackTitle: 'sample',
      );
      final chapter = doc.chapters.single;
      expect(chapter.paragraphs.where((s) => s.startsWith('Patients')), [
        'Patients retained 14',
        'Patients retained 21',
        'Patients retained 39',
      ]);
      expect(
        chapter.paragraphs.where((s) => s == 'No increase was observed.'),
        hasLength(5),
      );
      expect(chapter.sourcePdfPages, [0, 0, 1, 1, 2, 2, 3, 4]);
    },
  );
  test(
    'figures, tables and prose have distinct paragraphs and retain physical page numbers',
    () {
      final doc = PdfReflowEngine.reflowPages(
        rawPages: [
          'We observed the same change\nFigure 1. An effect of 12.4%.\nThe margin was 1.2%.',
          '',
          '3 Results\nTable 2. Treatment groups.\nThe difference was not significant.',
        ],
        fallbackTitle: 'sample',
      );
      expect(doc.chapters.first.paragraphs, [
        'We observed the same change',
        'Figure 1. An effect of 12.4%.',
        'The margin was 1.2%.',
      ]);
      expect(doc.chapters.last.sourcePdfPages, [2, 2]);
      expect(doc.chapters.last.paragraphs, [
        'Table 2. Treatment groups.',
        'The difference was not significant.',
      ]);
    },
  );
  test(
    'common English and Chinese headings agree with paper guide section names',
    () {
      final doc = PdfReflowEngine.reflowPages(
        rawPages: [
          'Abstract\nWe tested whether reading helped.\nMethods\nWe collected 20 notes.',
          '研究结果\n我们发现两组没有显著差异。\n局限性\n样本量小，结论仍需验证。',
        ],
        fallbackTitle: 'bilingual',
      );
      expect(doc.chapters.map((c) => c.title), [
        'Abstract',
        'Methods',
        '研究结果',
        '局限性',
      ]);
      expect(doc.chapters.last.sourcePdfPages, [1]);
      expect(doc.chapters.last.paragraphs.single, '样本量小，结论仍需验证。');
    },
  );
}
