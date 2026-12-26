import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/features/reader/domain/reader_session_controller.dart';
import 'package:lingfer/features/reader/ui/reader_page_layout.dart';

ReaderWindowData makeWindow(List<String> texts, {int perChapter = 3}) {
  final paragraphs = List.generate(
    texts.length,
    (i) => Paragraph(
      id: 'p$i',
      bookId: 'test',
      chapterId: 'c${i ~/ perChapter}',
      index: i,
      content: texts[i],
    ),
  );
  return ReaderWindowData(
    book: Book(
      id: 'test',
      title: 'A book',
      author: 'Reader',
      sourceType: 'epub',
      filePath: 'sample.epub',
      addedAt: DateTime(2026),
      progressPercent: 0,
    ),
    activeChapterIndex: 0,
    chapters: const [],
    windowParagraphs: paragraphs,
    totalBookParagraphs: texts.length,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final (width, height, scale) in [
    (268.0, 448.0, 1.5),
    (446.0, 700.0, 1.0),
    (638.0, 244.0, 1.3),
  ]) {
    test(
      'exact coverage forward and backward across chapters at $width x $height, scale $scale',
      () {
        final text = List.generate(
          10,
          (i) =>
              '[$i] “${'Take the boat. ' * 6}”\n'
              '${i == 3 ? 'a' * 445 : ''} We sat on a river bank. 👩🏽‍🚀\nAme\u0301lie said yes.  ',
        );
        final window = makeWindow(text);
        final planner = ReaderPageLayout(
          width: width,
          height: height,
          style: const TextStyle(fontSize: 20, height: 2.35),
          scaler: TextScaler.linear(scale),
          locale: null,
          glossHeadroom: 19,
        );
        for (final backwards in [false, true]) {
          var point = (index: backwards ? text.length : 0, offset: 0);
          final pieces = <ReaderSlice>[];
          var pageCount = 0;
          while (true) {
            final page = backwards
                ? planner.backward(window, point)
                : planner.forward(window, point);
            if (page == null) break;
            expect(page.contentHeight, lessThanOrEqualTo(height));
            expect(
              page.slices.map((s) => s.paragraph.chapterId).toSet(),
              hasLength(1),
            );
            expect(backwards ? page.after : page.start, point);
            if (backwards) {
              pieces.insertAll(0, page.slices);
            } else {
              pieces.addAll(page.slices);
            }
            point = backwards ? page.start : page.after;
            if (++pageCount > 250) fail('no progress');
          }
          expect(pageCount, greaterThan(4));
          for (var i = 0; i < text.length; i++) {
            final parts = pieces.where((p) => p.paragraph.index == i);
            expect(parts.map((s) => s.text).join(), text[i]);
            for (final s in parts) {
              expect(CharacterRange.at(text[i], s.start).current, isEmpty);
              expect(CharacterRange.at(text[i], s.end).current, isEmpty);
            }
          }
        }
      },
    );
  }
  test(
    'an enormous paragraph is handled at a far offset without losing the next character',
    () {
      final text = '🧑🏻‍💻 ' * 20000;
      final window = makeWindow([text]);
      const planner = ReaderPageLayout(
        width: 285,
        height: 360,
        style: TextStyle(fontSize: 20, height: 1.6),
        scaler: TextScaler.noScaling,
        locale: null,
        glossHeadroom: 0,
      );
      final offset = CharacterRange.at(text, 75330).stringBeforeLength;
      final point = (index: 0, offset: offset);
      final page = planner.forward(window, point)!;
      final prev = planner.backward(window, point)!;
      expect(page.start, point);
      expect(prev.after, point);
      expect(page.slices.single.end, greaterThan(offset));
      expect(prev.slices.single.start, lessThan(offset));
    },
  );
}
