import '../../../core/db/app_database.dart';

/// One source position shared by progress, the contents sheet and bookmarks.
/// PDF page and offset always refer to the original file, never reflow pages.
class ReaderLocation {
  const ReaderLocation(
    this.paragraph, {
    this.offset = 0,
    this.pdfPage,
    this.pdfFraction,
  });
  final Paragraph paragraph;
  final int offset;
  final int? pdfPage;
  final double? pdfFraction;

  String get excerpt {
    if (pdfPage != null && paragraph.sourcePdfPage != pdfPage) return '';
    final text = paragraph.content;
    final tail = text.substring(offset.clamp(0, text.length)).trim();
    return String.fromCharCodes(tail.runes.take(96));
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
    return mark.paragraphId == paragraph.id && mark.textOffset == offset;
  }
}
