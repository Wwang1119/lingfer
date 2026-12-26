import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/features/reader/domain/reader_location.dart';

void main() {
  ReaderLocation location(String text, int offset) => ReaderLocation(
    Paragraph(id: 'p', bookId: 'b', chapterId: 'c', index: 0, content: text),
    offset: offset,
  );

  test(
    'restored UTF-16 offsets and legacy marks point at complete characters',
    () {
      for (final cluster in ['🦊', 'e\u0301', '👨‍👩‍👧‍👦', '☀️', '🇨🇳']) {
        final text = 'a${cluster}b';
        for (var i = 1; i <= cluster.length; i++) {
          final point = location(text, i);
          expect(point.offset, 1);
          expect(point.excerpt, '${cluster}b');
          final mark = point.bookmark();
          expect(mark.textOffset, 1);
          expect(point.matches(mark.copyWith(textOffset: i)), isTrue);
          expect(location(text, cluster.length + 1).matches(mark), isFalse);
        }
        expect(location('a$cluster', 9000).excerpt, cluster);
      }
      expect(location('', 1).offset, 0);
      expect(location('text', -8).offset, 0);
    },
  );

  test('a 96-character preview contains the whole last character', () {
    final prefix = 'w' * 95;
    expect(location('$prefix👩🏽‍💻x', 0).excerpt, '$prefix👩🏽‍💻');
  });
}
