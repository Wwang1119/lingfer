import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../../../core/ai/ai_text.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/reader_dao.dart';
import 'pdf_source_anchor.dart';
import 'reading_mode.dart';

enum ComprehensionGuideStyle {
  academic('academic'),
  literary('literary');

  const ComprehensionGuideStyle(this.wireValue);
  final String wireValue;

  static ComprehensionGuideStyle defaultForBook(Book book, ReadingMode mode) {
    if (book.sourceType == 'catalog') {
      return ComprehensionGuideStyle.literary;
    }
    if (book.sourceType == 'pdf') {
      return ComprehensionGuideStyle.academic;
    }
    return mode == ReadingMode.study
        ? ComprehensionGuideStyle.literary
        : ComprehensionGuideStyle.academic;
  }
}

/// Multi-layer context envelope (`Stage G3`, Section 5.3):
/// Places byte-identical `L1 + L2` at the very start of `<document_context>`
/// to maximize DeepSeek Prefix KV Cache hits across consecutive passages.
@immutable
class BookContextEnvelope {
  const BookContextEnvelope({
    required this.bookId,
    required this.bookPrefix,
    required this.chapterPath,
    required this.targetPassage,
    required this.style,
    this.sourceLanguage = 'en',
    this.figureCaptions = '',
    this.termDefinitions = '',
    this.surroundingContext = '',
  });

  final String bookId;
  final String bookPrefix;
  final String chapterPath;
  final String figureCaptions;
  final String termDefinitions;
  final String surroundingContext;
  final String targetPassage;
  final ComprehensionGuideStyle style;
  final String sourceLanguage;

  String get paragraphHash =>
      sha256.convert(utf8.encode(targetPassage.trim())).toString();

  String get contextHash {
    final langSuffix = sourceLanguage == 'en' ? '' : '|$sourceLanguage';
    final raw =
        '$bookPrefix|$chapterPath|$figureCaptions|$surroundingContext|$termDefinitions|${style.wireValue}$langSuffix';
    return sha256.convert(utf8.encode(raw)).toString();
  }

  BookContextEnvelope withTarget(String target) => BookContextEnvelope(
    bookId: bookId,
    sourceLanguage: sourceLanguage,
    style: style,
    targetPassage: target,
    bookPrefix: AiText.prefix(bookPrefix, AiText.overview),
    chapterPath: AiText.prefix(chapterPath, AiText.chapter),
    figureCaptions: AiText.prefix(figureCaptions, AiText.extra),
    termDefinitions: AiText.prefix(termDefinitions, AiText.extra),
    surroundingContext: AiText.prefix(surroundingContext, AiText.overview),
  );

  BookContextEnvelope withStyle(ComprehensionGuideStyle nextStyle) {
    if (nextStyle == style) return this;
    return BookContextEnvelope(
      bookId: bookId,
      bookPrefix: bookPrefix,
      chapterPath: chapterPath,
      figureCaptions: figureCaptions,
      termDefinitions: termDefinitions,
      surroundingContext: surroundingContext,
      targetPassage: targetPassage,
      style: nextStyle,
      sourceLanguage: sourceLanguage,
    );
  }

  Map<String, dynamic> toTaskInputMap() => <String, dynamic>{
    'bookPrefix': bookPrefix,
    'chapterPath': chapterPath,
    if (figureCaptions.isNotEmpty) 'figureCaptions': figureCaptions,
    if (termDefinitions.isNotEmpty) 'termDefinitions': termDefinitions,
    if (surroundingContext.isNotEmpty) 'surroundingContext': surroundingContext,
    'targetPassage': targetPassage.trim(),
    'style': style.wireValue,
    if (sourceLanguage != 'en') 'lang': sourceLanguage,
  };

  /// Produces byte-for-byte identical XML layout matching `server/proxy/index.js`
  /// `buildTaskUserContent`, placing `L1 + L2` first for DeepSeek prefix caching.
  String toXmlUserMessage() {
    final parts = <String>[
      '<document_context>',
      '<book_overview>\n$bookPrefix\n</book_overview>',
      '<chapter_path>$chapterPath</chapter_path>',
    ];
    if (figureCaptions.trim().isNotEmpty) {
      parts.add(
        '<figure_captions>\n${figureCaptions.trim()}\n</figure_captions>',
      );
    }
    if (termDefinitions.trim().isNotEmpty) {
      parts.add(
        '<term_definitions>\n${termDefinitions.trim()}\n</term_definitions>',
      );
    }
    if (surroundingContext.trim().isNotEmpty) {
      parts.add(
        '<surrounding_paragraphs>\n${surroundingContext.trim()}\n</surrounding_paragraphs>',
      );
    }
    final langAttr = sourceLanguage == 'en' ? '' : ' lang="$sourceLanguage"';
    parts.addAll(<String>[
      '</document_context>',
      '',
      '<target_passage style="${style.wireValue}"$langAttr>',
      targetPassage.trim(),
      '</target_passage>',
    ]);
    return parts.join('\n');
  }
}

class BookContextEnvelopeBuilder {
  BookContextEnvelopeBuilder({required ReaderDao readerDao})
    : _readerDao = readerDao;

  final ReaderDao _readerDao;

  static final RegExp _figRefRe = RegExp(
    r'\b(Figure|Fig\.?|Table)\s+(\d+)\b',
    caseSensitive: false,
  );
  static final RegExp _acronymRe = RegExp(r'\b[A-Z][A-Z0-9-]{1,9}\b');
  static final RegExp _symbolRe = RegExp(r'[α-ωΑ-ΩλμσθΔΩ]');
  static const Set<String> _ignoredAcronyms = <String>{
    'II',
    'III',
    'IV',
    'VI',
    'VII',
    'VIII',
    'IX',
    'PDF',
    'FIG',
    'USA',
    'UK',
  };

  Future<BookContextEnvelope> build({
    required Book book,
    required List<Chapter> chapters,
    required String targetPassage,
    required ComprehensionGuideStyle style,
    String sourceLanguage = 'en',
    String? anchorParagraphId,
    int? sourcePdfPage,
  }) async {
    final text = targetPassage.trim();
    final anchor = await _resolveAnchor(
      book.id,
      text,
      anchorParagraphId,
      sourcePdfPage,
    );
    if (anchor == null) {
      // A detached quote (e.g. OCR) or an ambiguous match has no verified
      // chapter. Do not attach the opening chapter or unrelated neighbors.
      return BookContextEnvelope(
        bookId: book.id,
        bookPrefix: '',
        chapterPath: '',
        targetPassage: text,
        style: style,
        sourceLanguage: sourceLanguage,
      );
    }
    final opening = (await _readerDao.rangeForBook(
      book.id,
      0,
      2,
    )).map((p) => p.content.trim()).where((s) => s.isNotEmpty).join('\n');
    final prefix = [
      book.title.trim(),
      if (opening.isNotEmpty)
        _clipWords(opening, maxWords: 155, fromEnd: false),
    ].join('\n');
    final nearby = await _readerDao.rangeForBook(
      book.id,
      (anchor.index - 2).clamp(0, anchor.index),
      anchor.index < 2 ? anchor.index + 2 : 4,
    );
    final local = nearby.indexWhere((p) => p.id == anchor.id);
    final chapter = chapters
        .where((ch) => ch.id == anchor.chapterId && ch.bookId == book.id)
        .firstOrNull;
    return BookContextEnvelope(
      bookId: book.id,
      bookPrefix: prefix,
      chapterPath: chapter?.title ?? '',
      figureCaptions: await _captions(text, book.id),
      surroundingContext: _buildSurroundingFromParagraphs(nearby, local),
      termDefinitions: await _definitions(text, book.id, anchor.index),
      targetPassage: text,
      style: style,
      sourceLanguage: sourceLanguage,
    ).withTarget(text);
  }

  Future<Paragraph?> _resolveAnchor(
    String bookId,
    String text,
    String? id,
    int? page,
  ) async {
    if (text.isEmpty) return null;
    if (page != null) {
      return resolvePdfSource(
        page: page,
        sentence: text,
        candidates: await _readerDao.getParagraphsForPdfPage(bookId, page),
      );
    }
    if (id != null) {
      final p = await _readerDao.getParagraphById(id);
      if (p == null || p.bookId != bookId) return null;
      return p;
    }
    final matches = await _readerDao.matchingPassage(bookId, text);
    return matches.length == 1 ? matches.single : null;
  }

  static String _buildSurroundingFromParagraphs(
    List<Paragraph> allParas,
    int matchIdx,
  ) {
    if (matchIdx < 0 || allParas.isEmpty) return '';
    final parts = <String>[];
    if (matchIdx > 0) {
      final prevRaw = <String>[
        if (matchIdx > 1) allParas[matchIdx - 2].content.trim(),
        allParas[matchIdx - 1].content.trim(),
      ].join(' ');
      final prev140 = _clipWords(prevRaw, maxWords: 140, fromEnd: true);
      if (prev140.isNotEmpty) parts.add('[Previous] $prev140');
    }
    if (matchIdx + 1 < allParas.length) {
      final next60 = _clipWords(
        allParas[matchIdx + 1].content.trim(),
        maxWords: 60,
        fromEnd: false,
      );
      if (next60.isNotEmpty) parts.add('[Following] $next60');
    }
    return parts.join('\n');
  }

  Future<String> _captions(String text, String bookId) async {
    final captions = <String>{};
    for (final ref in _figRefRe.allMatches(text).take(4)) {
      final number = int.tryParse(ref.group(2) ?? '');
      if (number == null) continue;
      final p = await _readerDao.findCaption(
        bookId,
        table: (ref.group(1) ?? '').toLowerCase().startsWith('tab'),
        number: number,
      );
      if (p != null) {
        captions.add(_clipWords(p.content, maxWords: 38, fromEnd: false));
      }
      if (captions.length >= 2) break;
    }
    return captions.join('\n');
  }

  Future<String> _definitions(
    String text,
    String bookId,
    int beforeIndex,
  ) async {
    if (beforeIndex <= 0) return '';
    final terms = <String>{
      for (final m in _acronymRe.allMatches(text))
        if (!_ignoredAcronyms.contains(m.group(0)!)) m.group(0)!,
      for (final m in _symbolRe.allMatches(text)) m.group(0)!,
    };
    final definitions = <String>{};
    for (final term in terms.take(4)) {
      final matches = await _readerDao.matchingPassage(
        bookId,
        term,
        beforeIndex: beforeIndex,
        limit: 6,
      );
      for (final p in matches) {
        final offset = p.content.indexOf(term);
        if (offset < 0) continue;
        definitions.add(_extractSentenceAt(p.content, offset));
        break;
      }
      if (definitions.length >= 2) break;
    }
    return definitions.join('\n');
  }

  static String _extractSentenceAt(String text, int offset) {
    var s = offset;
    while (s > 0 && !'.!?;\n'.contains(text[s - 1])) {
      s--;
    }
    var e = offset;
    while (e < text.length && !'.!?;\n'.contains(text[e])) {
      e++;
    }
    if (e < text.length) e++;
    return _clipWords(
      text.substring(s, e).trim(),
      maxWords: 35,
      fromEnd: false,
    );
  }

  static String _clipWords(
    String text, {
    required int maxWords,
    required bool fromEnd,
  }) {
    final words = text
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList(growable: false);
    if (words.length <= maxWords) return words.join(' ');
    return fromEnd
        ? words.sublist(words.length - maxWords).join(' ')
        : words.sublist(0, maxWords).join(' ');
  }
}
