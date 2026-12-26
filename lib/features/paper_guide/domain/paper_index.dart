import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../../core/db/app_database.dart';

String paperDigest(String text) => sha256.convert(utf8.encode(text)).toString();

enum PaperTopic {
  question('研究问题'),
  methods('研究方法'),
  findings('主要结果'),
  limits('局限与适用条件');

  const PaperTopic(this.label);
  final String label;
}

/// The account, file path and title are never used for cross-file matching.
/// A fresh import gets a new identity even if its visible title is unchanged.
class PaperEdition {
  PaperEdition(Book book)
    : id = book.id,
      imported = book.addedAt.millisecondsSinceEpoch ~/ 1000,
      contentHash = book.contentHash;
  final String id;
  final int imported;
  final String? contentHash;

  bool matches(Book? book) =>
      book != null &&
      book.id == id &&
      book.contentHash == contentHash &&
      book.addedAt.millisecondsSinceEpoch ~/ 1000 == imported;
}

/// Offsets are half-open UTF-16 source ranges, independent of the typesetter.
class PaperAnchor {
  PaperAnchor(Paragraph p, this.chapter, this.ordinal, {required this.digest})
    : id = p.id,
      book = p.bookId,
      chapterId = p.chapterId,
      index = p.index,
      page = p.sourcePdfPage,
      length = p.content.length;
  final String id, book, chapterId, digest;
  final int index, chapter, ordinal, length;
  final int? page;

  bool matches(Paragraph? p) =>
      p != null &&
      p.bookId == book &&
      p.id == id &&
      p.index == index &&
      p.chapterId == chapterId &&
      p.sourcePdfPage == page &&
      p.content.length == length &&
      paperDigest(p.content) == digest;

  String get label => page == null
      ? '第 ${chapter + 1} 章 · 第 ${ordinal + 1} 段'
      : '第 ${page! + 1} 页 · 第 ${index + 1} 段';
}

class PaperSourceLine {
  const PaperSourceLine(this.anchor, this.start, this.text, {this.score = 0});
  final PaperAnchor anchor;
  final int start;
  final String text;
  final int score;
  int get end => start + text.length;

  bool matches(Paragraph? p) =>
      anchor.matches(p) &&
      text.trim().isNotEmpty &&
      start >= 0 &&
      end <= p!.content.length &&
      p.content.substring(start, end) == text;
}

class PaperSection {
  const PaperSection({
    required this.index,
    required this.level,
    required this.title,
    required this.first,
    required this.endExclusive,
    required this.paragraphs,
    required this.characters,
    required this.isAbstract,
    required this.hints,
    required this.captions,
    required this.anchors,
  });
  final int index, level, endExclusive, paragraphs, characters;
  final String title;
  final PaperSourceLine first;
  final bool isAbstract;
  final Map<PaperTopic, PaperSourceLine> hints;
  final List<PaperSourceLine> captions;
  final List<PaperAnchor> anchors;
  int get start => first.anchor.index;
}

class PaperIndex {
  const PaperIndex({
    required this.edition,
    required this.version,
    required this.paragraphCount,
    required this.sections,
    required this.mappedPages,
    required this.physicalPages,
    required this.hasUnmappedText,
    required this.hasFormula,
  });

  final PaperEdition edition;
  final String version;
  final int paragraphCount;
  final List<PaperSection> sections;
  final Set<int> mappedPages;
  final int? physicalPages;
  final bool hasUnmappedText;
  final bool hasFormula;
  bool get hasText => sections.isNotEmpty;
  List<int> get abstracts => [
    for (final s in sections)
      if (s.isAbstract) s.index,
  ];

  /// Missing pages are reported only for verified physical mappings. An
  /// unnumbered old import must not be labelled as an entirely scanned PDF.
  List<({int first, int last})> get gaps {
    if (hasUnmappedText || physicalPages == null) return const [];
    final result = <({int first, int last})>[];
    int next = 0;
    for (final page in mappedPages.toList()..sort()) {
      if (page > next) result.add((first: next, last: page - 1));
      next = page + 1;
    }
    if (next < physicalPages!) {
      result.add((first: next, last: physicalPages! - 1));
    }
    return result;
  }

  String get missingPageLabel => gaps
      .map(
        (range) => range.first == range.last
            ? '${range.first + 1}'
            : '${range.first + 1}–${range.last + 1}',
      )
      .join('、');

  PaperSelection select([Set<int>? selected]) {
    final chosen = sections
        .where((s) => selected == null || selected.contains(s.index))
        .toList();
    if (selected != null &&
        (chosen.isEmpty || chosen.length != selected.length)) {
      throw const PaperChanged();
    }
    return PaperSelection(chosen);
  }
}

class PaperSelection {
  PaperSelection(this.sections) {
    for (final s in sections) {
      paragraphs += s.paragraphs;
      characters += s.characters;
      for (final entry in s.hints.entries) {
        final old = hints[entry.key], current = entry.value;
        if (old == null ||
            old.score < current.score ||
            (old.score == current.score && entry.key == PaperTopic.limits)) {
          hints[entry.key] = current;
        }
      }
    }
  }
  final List<PaperSection> sections;
  final Map<PaperTopic, PaperSourceLine> hints = {};
  int paragraphs = 0, characters = 0;

  List<PaperSourceLine> get recommended {
    final seen = <String>{};
    final choices = <PaperSourceLine>[];
    for (final role in [
      PaperTopic.question,
      PaperTopic.findings,
      PaperTopic.limits,
      PaperTopic.methods,
    ]) {
      final line = hints[role];
      if (line != null && seen.add(line.anchor.id)) choices.add(line);
      if (choices.length == 3) break;
    }
    return choices;
  }
}

class PaperChanged implements Exception {
  const PaperChanged();
}

class PaperScanCancelled implements Exception {
  const PaperScanCancelled();
}
