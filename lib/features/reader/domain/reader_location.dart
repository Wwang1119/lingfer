import 'package:characters/characters.dart';

import '../../../core/db/app_database.dart';

/// One source position shared by progress, the contents sheet and bookmarks.
/// PDF page and offset always refer to the original file, never reflow pages.
class ReaderLocation {
  const ReaderLocation(
    this.paragraph, {
    int offset = 0,
    this.pdfPage,
    this.pdfFraction,
  }) : _offset = offset;
  final Paragraph paragraph;
  final int _offset;
  final int? pdfPage;
  final double? pdfFraction;

  /// Legacy imports and remote cursors can land in a surrogate pair or a
  /// combining sequence. Both display modes must start on the same character.
  int get offset => _characterStart(_offset);

  int _characterStart(int raw) {
    final text = paragraph.content;
    if (text.isEmpty || raw <= 0) return 0;
    final index = raw.clamp(0, text.length - 1);
    return CharacterRange.at(text, index).stringBeforeLength;
  }

  String get excerpt {
    if (pdfPage != null && paragraph.sourcePdfPage != pdfPage) return '';
    final text = paragraph.content;
    return text.substring(offset).trim().characters.take(96).toString();
  }

  ReadingBookmark bookmark() {
    final page = pdfPage;
    final pin = page == null
        ? 'text:${paragraph.id}:$offset'
        : 'pdf:$page:${((pdfFraction ?? 0) * 1000).round()}';
    return ReadingBookmark(
      id: 'pin:${paragraph.bookId}:$pin',
      bookId: paragraph.bookId,
      paragraphId: paragraph.id,
      textOffset: offset,
      pdfPage: pdfPage,
      pdfFraction: pdfFraction,
      excerpt: excerpt,
      createdAt: DateTime.now(),
    );
  }

  bool matches(ReadingBookmark mark) {
    if (paragraph.bookId != mark.bookId) return false;
    if (pdfPage != null || mark.pdfPage != null) {
      return mark.pdfPage == pdfPage &&
          ((mark.pdfFraction ?? 0) - (pdfFraction ?? 0)).abs() < .001;
    }
    return mark.paragraphId == paragraph.id &&
        _characterStart(mark.textOffset) == offset;
  }
}
