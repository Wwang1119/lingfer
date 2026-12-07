import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/reader_dao.dart';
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
        if (surroundingContext.isNotEmpty)
          'surroundingContext': surroundingContext,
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
    final langAttr =
        sourceLanguage == 'en' ? '' : ' lang="$sourceLanguage"';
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
  static final Map<String, String> _l1PrefixCache = <String, String>{};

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
  }) async {
    final allParas = await _readerDao.getParagraphsForBookPaginated(
      bookId: book.id,
      offset: 0,
      limit: 4000,
    );

    // L1: Byte-identical book title + opening 2 paragraphs (~220 tokens)
    final l1 = _l1PrefixCache.putIfAbsent(book.id, () {
      final opening = allParas
          .take(2)
          .map((p) => p.content.trim())
          .where((s) => s.isNotEmpty)
          .join('\n');
      final clippedOpening = _clipWords(opening, maxWords: 155, fromEnd: false);
      return opening.isEmpty ? book.title.trim() : '${book.title.trim()}\n$clippedOpening';
    });

    // Locate anchor paragraph in SQLite `paragraphs` table
    final matchIdx = _locateParagraphIndex(
      allParas: allParas,
      targetPassage: targetPassage,
      anchorParagraphId: anchorParagraphId,
    );

    // L2: Chapter path (~20 tokens)
    var chapterPath = chapters.isNotEmpty ? chapters.first.title : book.title;
    if (matchIdx >= 0 && matchIdx < allParas.length) {
      final cid = allParas[matchIdx].chapterId;
      for (final ch in chapters) {
        if (ch.id == cid) {
          chapterPath = ch.title;
          break;
        }
      }
    }

    // L2.5: Figure / Table captions (~30 tokens)
    final figureCaptions = _extractReferencedCaptions(targetPassage, allParas);

    // L3: Prev paragraph last 140 words + Next paragraph first 60 words from SQLite `paragraphs`
    final surrounding = _buildSurroundingFromParagraphs(allParas, matchIdx);

    // L3.5: First-occurrence definition sentences for acronyms / symbols (~60 tokens)
    final definitions = _extractTermDefinitions(
      targetPassage: targetPassage,
      allParas: allParas,
      beforeIndex: matchIdx >= 0 ? matchIdx : allParas.length,
    );

    return BookContextEnvelope(
      bookId: book.id,
      bookPrefix: l1,
      chapterPath: chapterPath,
      figureCaptions: figureCaptions,
      termDefinitions: definitions,
      surroundingContext: surrounding,
      targetPassage: targetPassage.trim(),
      style: style,
      sourceLanguage: sourceLanguage,
    );
  }

  static int _locateParagraphIndex({
    required List<Paragraph> allParas,
    required String targetPassage,
    String? anchorParagraphId,
  }) {
    if (allParas.isEmpty) return -1;
    if (anchorParagraphId != null) {
      final exact = allParas.indexWhere((p) => p.id == anchorParagraphId);
      if (exact >= 0) return exact;
    }
    final probe = targetPassage
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), ' ');
    if (probe.isEmpty) return 0;
    final shortProbe = probe.substring(0, math.min(48, probe.length));
    for (var i = 0; i < allParas.length; i++) {
      final norm =
          allParas[i].content.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
      if (norm.contains(shortProbe)) return i;
    }
    final probeTokens = RegExp(r'[a-z]{4,}')
        .allMatches(probe)
        .map((m) => m.group(0)!)
        .toSet();
    if (probeTokens.isEmpty) return 0;
    var bestIdx = 0;
    var bestHits = 0;
    for (var i = 0; i < allParas.length; i++) {
      final lower = allParas[i].content.toLowerCase();
      var hits = 0;
      for (final tok in probeTokens) {
        if (lower.contains(tok)) hits++;
      }
      if (hits > bestHits) {
        bestHits = hits;
        bestIdx = i;
      }
    }
    return bestHits > 0 ? bestIdx : 0;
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

  static String _extractReferencedCaptions(
    String targetPassage,
    List<Paragraph> allParas,
  ) {
    final refs = _figRefRe.allMatches(targetPassage).toList();
    if (refs.isEmpty) return '';
    final found = <String>[];
    final seenKeys = <String>{};
    for (final m in refs) {
      final isTable = (m.group(1) ?? '').toLowerCase().startsWith('tab');
      final numStr = m.group(2) ?? '';
      final key = '${isTable ? "table" : "fig"}:$numStr';
      if (!seenKeys.add(key)) continue;
      final capRe = RegExp(
        isTable
            ? r'^\s*Table\s+' + numStr + r'\b'
            : r'^\s*(?:Figure|Fig\.?)\s+' + numStr + r'\b',
        caseSensitive: false,
      );
      for (final p in allParas) {
        if (capRe.hasMatch(p.content)) {
          found.add(_clipWords(p.content.trim(), maxWords: 38, fromEnd: false));
          break;
        }
      }
      if (found.length >= 2) break;
    }
    return found.join('\n');
  }

  static String _extractTermDefinitions({
    required String targetPassage,
    required List<Paragraph> allParas,
    required int beforeIndex,
  }) {
    final terms = <String>{};
    for (final m in _acronymRe.allMatches(targetPassage)) {
      final tok = m.group(0)!;
      if (!_ignoredAcronyms.contains(tok)) terms.add(tok);
    }
    for (final m in _symbolRe.allMatches(targetPassage)) {
      terms.add(m.group(0)!);
    }
    if (terms.isEmpty) return '';

    final defs = <String>[];
    final cap = beforeIndex.clamp(0, allParas.length);
    for (final term in terms) {
      for (var i = 0; i < cap; i++) {
        final content = allParas[i].content;
        final pos = content.indexOf(term);
        if (pos >= 0) {
          defs.add(_extractSentenceAt(content, pos));
          break;
        }
      }
      if (defs.length >= 2) break;
    }
    return defs.join('\n');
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
    return _clipWords(text.substring(s, e).trim(), maxWords: 35, fromEnd: false);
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
