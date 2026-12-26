part of 'learning_journal.dart';

class PositionMatch {
  const PositionMatch(this.book, this.paragraph);
  final Book book;
  final Paragraph paragraph;
}

extension JournalPositions on LearningJournal {
  Future<Book?> _book(String? key) async {
    if (key == null || !SyncKeys.position.hasMatch(key)) return null;
    final book = await db.booksDao.getBookByContentHash(key.split(':').last);
    return editionKey(book) == key ? book : null;
  }

  Future<Paragraph?> _atIndex(String bookId, int index) =>
      (db.select(db.paragraphs)
            ..where((r) => r.bookId.equals(bookId) & r.index.equals(index))
            ..limit(1))
          .getSingleOrNull();

  Future<int?> _chapter(Paragraph paragraph) async {
    final chapter =
        await (db.select(db.chapters)..where(
              (row) =>
                  row.bookId.equals(paragraph.bookId) &
                  row.id.equals(paragraph.chapterId),
            ))
            .getSingleOrNull();
    return chapter?.index;
  }

  Future<SyncMap?> _positionPayload(Book book) async {
    if (book.progressParagraphId == null) return null;
    final paragraph = await db.readerDao.getParagraphById(
      book.progressParagraphId!,
    );
    if (paragraph == null || paragraph.bookId != book.id) return null;
    final chapter = await _chapter(paragraph);
    if (chapter == null) return null;
    final page = book.progressPdfPage;
    if (page != null &&
        (book.sourceType != 'pdf' ||
            paragraph.sourcePdfPage != null &&
                page != paragraph.sourcePdfPage)) {
      return null;
    }
    return {
      'parser': 1,
      'section': chapter,
      'paragraph': paragraph.index,
      'offset': (book.progressOffset ?? 0).clamp(0, paragraph.content.length),
      'anchor': syncDigest(paragraph.content),
      'page': page,
      'fraction': page == null
          ? null
          : (book.progressPdfFraction ?? 0.0).clamp(0.0, 1.0),
    };
  }

  /// A matching title, filename, percentage or random book UUID is never enough.
  Future<PositionMatch?> matchPosition(SyncSnapshot snapshot) async {
    final data = snapshot.payload;
    if (snapshot.kind != 'position' ||
        data == null ||
        !validPayload('position', snapshot.key, data)) {
      return null;
    }
    final book = await _book(snapshot.key);
    if (book == null) return null;
    final p = await _atIndex(book.id, data['paragraph'] as int);
    if (p == null ||
        syncDigest(p.content) != data['anchor'] ||
        await _chapter(p) != data['section'] ||
        (data['offset'] as int) > p.content.length) {
      return null;
    }
    final page = data['page'];
    if (page != null && (book.sourceType != 'pdf' || p.sourcePdfPage != page)) {
      return null;
    }
    return PositionMatch(book, p);
  }

  Future<void> _acceptPosition(SyncSnapshot snapshot) async {
    if (snapshot.payload == null) return;
    final match = await matchPosition(snapshot);
    if (match == null) {
      throw const SyncFailure('unmatched', '请先导入同一版文件。内容或段落不一致时会保留本机位置。');
    }
    final payload = snapshot.payload!;
    final book = match.book, p = match.paragraph;
    final stats = (await _one(
      '''SELECT COUNT(*) AS paragraphs, MAX(source_pdf_page) AS max_page
      FROM paragraphs WHERE book_id=?''',
      [book.id],
    ))!;
    final count = stats.read<int>('paragraphs');
    final pages = (stats.readNullable<int>('max_page') ?? 0) + 1;
    final offset = payload['offset'] as int, page = payload['page'] as int?;
    final fraction = (payload['fraction'] as num?)?.toDouble();
    final percent = page == null
        ? (p.index + (p.content.isEmpty ? 0 : offset / p.content.length)) /
              count
        : (page + (fraction ?? 0)) / pages;
    await (db.update(db.books)..where((b) => b.id.equals(book.id))).write(
      BooksCompanion(
        progressParagraphId: Value(p.id),
        progressOffset: Value(offset),
        progressPdfPage: Value(page),
        progressPdfFraction: Value(fraction),
        progressPercent: Value(percent.clamp(0.0, 1.0)),
        lastOpenedAt: Value(DateTime.now()),
      ),
    );
  }
}
