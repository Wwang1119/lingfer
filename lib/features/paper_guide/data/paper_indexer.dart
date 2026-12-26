import 'dart:convert';

import '../../../core/db/app_database.dart';
import '../../../core/reading/academic_text.dart';
import '../domain/paper_index.dart';
import '../domain/paper_signals.dart';

/// Scanning has no AI client, network dependency, or persistent content cache.
/// Only the selected excerpts and per-paragraph fingerprints survive a batch.
class PaperIndexer {
  const PaperIndexer(this.db);
  final AppDatabase db;

  Future<PaperIndex> scan(
    Book book, {
    int? physicalPages,
    bool Function()? cancelled,
    void Function(int read, int total)? onProgress,
    int batchSize = 96,
  }) async {
    if (batchSize < 1 || batchSize > 512) throw ArgumentError.value(batchSize);
    void check() {
      if (cancelled?.call() == true) throw const PaperScanCancelled();
    }

    check();
    final edition = PaperEdition(book);
    await _sameBook(edition);
    final dao = db.readerDao;
    final chapters = await dao.getChaptersForBook(book.id);
    final byId = {for (final chapter in chapters) chapter.id: chapter};
    final total = await dao.countParagraphsForBook(book.id);
    if (total == 0) throw const PaperChanged();
    final sections = <PaperSection>[];
    final mapped = <int>{};
    bool unmapped = false, formula = false;
    var highPage = -1;
    String? currentChapter;
    int ordinal = 0, processed = 0;
    _SectionDraft? section;
    void finish() {
      if (section != null) sections.add(section!.finish(sections.length));
      section = null;
    }

    // Use an ordered digest chain independent of the batch size and layout.
    String version = paperDigest(
      jsonEncode([
        'local-outline-1',
        book.contentHash,
        total,
        for (final c in chapters) [c.index, c.title],
      ]),
    );
    while (processed < total) {
      check();
      final batch = await dao.rangeForBook(book.id, processed, batchSize);
      check();
      if (batch.isEmpty) throw const PaperChanged();
      for (final p in batch) {
        final chapter = byId[p.chapterId];
        if (p.index != processed || chapter == null || p.bookId != book.id) {
          throw const PaperChanged();
        }
        processed++;
        if (currentChapter != chapter.id) {
          finish();
          ordinal = 0;
          currentChapter = chapter.id;
        }
        final digest = paperDigest(p.content);
        final page = p.sourcePdfPage;
        version = paperDigest('$version|${chapter.index}|$page|$digest');
        final anchor = PaperAnchor(p, chapter.index, ordinal++, digest: digest);
        if (page != null && page > highPage) highPage = page;
        final text = p.content.trim();
        if (text.isEmpty ||
            (book.sourceType == 'pdf' &&
                page == null &&
                text == '(No extractable text found in PDF.)')) {
          continue;
        }
        if (page != null && page >= 0) {
          mapped.add(page);
        } else {
          unmapped = true;
        }
        final level = AcademicText.headingLevel(text);
        if (level != null && section != null) finish();
        section ??= _SectionDraft(
          title: level == null ? chapter.title : text,
          level: level ?? AcademicText.headingLevel(chapter.title) ?? 1,
          first: PaperSignals.firstLine(anchor, p.content),
        );
        final current = section!;
        current.anchors.add(anchor);
        current.characters += p.content.length;
        if (level != null) continue;
        if (AcademicText.caption(text)) {
          current.captions.add(PaperSignals.firstLine(anchor, p.content));
        } else {
          formula = formula || PaperSignals.formula(text);
          PaperSignals.extract(
            into: current.hints,
            anchor: anchor,
            title: current.title,
            text: p.content,
          );
        }
      }
      onProgress?.call(processed, total);
      if (processed < total) await Future<void>.delayed(Duration.zero);
    }
    check();
    finish();
    await _sameBook(edition);
    if (processed != total ||
        total != await dao.countParagraphsForBook(book.id)) {
      throw const PaperChanged();
    }
    check();
    final count =
        physicalPages != null && physicalPages > highPage && physicalPages > 0
        ? physicalPages
        : null;
    return PaperIndex(
      edition: edition,
      version: version,
      paragraphCount: total,
      sections: List.unmodifiable(sections),
      mappedPages: Set.unmodifiable(mapped),
      physicalPages: count,
      hasUnmappedText: unmapped,
      hasFormula: formula,
    );
  }

  Future<void> _sameBook(PaperEdition edition) async {
    if (!edition.matches(await db.booksDao.getBookById(edition.id))) {
      throw const PaperChanged();
    }
  }

  /// Always validate the selected source against the live shelf before a jump.
  Future<Paragraph> resolve(PaperIndex index, PaperSourceLine line) async {
    await _sameBook(index.edition);
    final a = line.anchor;
    if (index.edition.id != a.book ||
        !index.sections.any(
          (s) =>
              a.index >= s.start &&
              a.index < s.endExclusive &&
              s.anchors.contains(a),
        )) {
      throw const PaperChanged();
    }
    final p = await db.readerDao.getParagraphById(a.id);
    if (!line.matches(p)) throw const PaperChanged();
    return p!;
  }
}

class _SectionDraft {
  _SectionDraft({
    required this.title,
    required this.level,
    required this.first,
  });
  final String title;
  final int level;
  final PaperSourceLine first;
  final anchors = <PaperAnchor>[];
  final hints = <PaperTopic, PaperSourceLine>{};
  final captions = <PaperSourceLine>[];
  int characters = 0;
  PaperSection finish(int index) => PaperSection(
    index: index,
    level: level,
    title: title,
    first: first,
    endExclusive: anchors.last.index + 1,
    paragraphs: anchors.length,
    characters: characters,
    isAbstract: PaperSignals.isAbstract(title),
    hints: Map.unmodifiable(hints),
    captions: List.unmodifiable(captions),
    anchors: List.unmodifiable(anchors),
  );
}
