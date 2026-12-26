import 'dart:math' as math;
import 'package:flutter/widgets.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/db/app_database.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../domain/reader_session_controller.dart';
import 'gloss_paragraph_layout.dart';

typedef ReaderPoint = ({int index, int offset});

/// Offsets always refer to the original paragraph (including whitespace).
/// Page and line numbers are never saved as reading positions.
class ReaderSlice {
  const ReaderSlice(this.paragraph, this.start, this.end);
  final Paragraph paragraph;
  final int start, end;
  String get text => paragraph.content.substring(start, end);
  bool get isLast => end == paragraph.content.length;
  ReaderPoint get first => (index: paragraph.index, offset: start);
  ReaderPoint get after => isLast
      ? (index: paragraph.index + 1, offset: 0)
      : (index: paragraph.index, offset: end);

  List<WordGloss> glosses(List<WordGloss> source) {
    if (start == 0 && isLast) return source;
    return [
      for (final g in source)
        if (g.start >= start && g.end <= end)
          WordGloss(
            start: g.start - start,
            end: g.end - start,
            surface: g.surface,
            lemma: g.lemma,
            shortZh: g.shortZh,
            level: g.level,
            frq: g.frq,
            kind: g.kind,
          ),
    ];
  }
}

class ReaderPage {
  const ReaderPage(this.slices, this.contentHeight);
  final List<ReaderSlice> slices;
  final double contentHeight;
  ReaderPoint get start => slices.first.first;
  ReaderPoint get after => slices.last.after;
  bool get atStart => start.index == 0 && start.offset == 0;
  bool isLast(int count) => after.index >= count;
}

class ReaderPageLayout {
  const ReaderPageLayout({
    required this.width,
    required this.height,
    required this.style,
    required this.scaler,
    required this.locale,
    required this.glossHeadroom,
  });
  final double width, height, glossHeadroom;
  final TextStyle style;
  final TextScaler scaler;
  final Locale? locale;
  static const paragraphGap = LingferTokens.space16;
  static const _maxRun = 8192;

  ReaderPage? forward(ReaderWindowData window, ReaderPoint start) =>
      _fit(window, start, back: false);

  ReaderPage? backward(ReaderWindowData window, ReaderPoint before) =>
      _fit(window, before, back: true);

  ReaderPage? _fit(
    ReaderWindowData window,
    ReaderPoint point, {
    required bool back,
  }) {
    final slices = <ReaderSlice>[];
    double used = 0;
    var index = point.index;
    var offset = point.offset;
    if (back && offset == 0) {
      index--;
      offset = -1;
    }
    while (index >= 0 && index < window.totalBookParagraphs) {
      final p = window.at(index);
      if (p == null ||
          (slices.isNotEmpty &&
              p.chapterId != slices.first.paragraph.chapterId)) {
        break;
      }
      final n = p.content.length;
      final start = back ? 0 : offset.clamp(0, n);
      final end = back && offset >= 0 ? offset.clamp(0, n) : n;
      if (start == end && n != 0) {
        index += back ? -1 : 1;
        offset = back ? -1 : 0;
        continue;
      }
      final gap = slices.isEmpty ? 0.0 : paragraphGap;
      final overhead = gap + 2 * LingferTokens.space4 + glossHeadroom;
      final space = height - used - overhead;
      if (space <= 0 && slices.isNotEmpty) break;
      final fit = _fitParagraph(
        p,
        start,
        end,
        space,
        back: back,
        allowOversize: slices.isEmpty,
      );
      if (fit == null) break;
      slices.add(fit.slice);
      used += overhead + fit.height;
      if (back ? fit.slice.start > 0 : !fit.slice.isLast) break;
      index += back ? -1 : 1;
      offset = back ? -1 : 0;
    }
    if (slices.isEmpty) return null;
    return ReaderPage(back ? slices.reversed.toList() : slices, used);
  }

  TextPainter _layout(String text) => buildGlossedBodyTextPainter(
    text: text,
    style: style,
    textScaler: scaler,
    locale: locale,
    heightBehavior: kUnifiedParagraphHeightBehavior,
    maxWidth: math.max(1, width),
  );

  /// Limit shaping work on huge paragraphs to a neighborhood of the anchor.
  /// Use a real line start as the cut, then re-measure that exact slice so
  /// line spacing, forced line breaks and fallback fonts are accounted for.
  ({ReaderSlice slice, double height})? _fitParagraph(
    Paragraph p,
    int start,
    int end,
    double space, {
    required bool back,
    required bool allowOversize,
  }) {
    final text = p.content;
    if (end - start > _maxRun) {
      if (back) {
        start = CharacterRange.at(text, end - _maxRun).stringBeforeLength;
      } else {
        end =
            text.length -
            CharacterRange.at(text, start + _maxRun).stringAfterLength;
      }
    }
    final body = text.substring(start, end);
    final painter = _layout(body);
    try {
      if (painter.height <= space || body.isEmpty) {
        return (slice: ReaderSlice(p, start, end), height: painter.height);
      }
      final lines = painter.computeLineMetrics();
      final cuts = <int>[0];
      for (final lm in lines.skip(1)) {
        final pos = painter.getPositionForOffset(
          Offset(0, lm.baseline - lm.ascent / 2),
        );
        final lineStart = painter.getLineBoundary(pos).start;
        if (lineStart > cuts.last && lineStart < body.length) {
          cuts.add(lineStart);
        }
      }
      cuts.add(body.length);
      var lo = 1, hi = cuts.length - 1, fitted = 0;
      ({ReaderSlice slice, double height})? best;
      while (lo <= hi) {
        final k = (hi + lo) ~/ 2;
        final slice = ReaderSlice(
          p,
          back ? start + cuts[cuts.length - 1 - k] : start,
          back ? end : start + cuts[k],
        );
        final measured = _layout(slice.text);
        final h = measured.height;
        measured.dispose();
        if (h <= space || (k == 1 && allowOversize)) {
          best = (slice: slice, height: h);
          fitted = k;
          lo = k + 1;
        } else {
          hi = k - 1;
        }
      }
      // Avoid leaving a single line stranded on the following page. When
      // other paragraphs already fit, move a lone first line with its body.
      if (fitted == 1 && !allowOversize && cuts.length > 2) return null;
      if (fitted >= 3 && cuts.length - 1 - fitted == 1) {
        final cut = back ? cuts[2] : cuts[fitted - 1];
        final adjusted = ReaderSlice(
          p,
          back ? start + cut : start,
          back ? end : start + cut,
        );
        final measured = _layout(adjusted.text);
        final h = measured.height;
        measured.dispose();
        if (h <= space) return (slice: adjusted, height: h);
      }
      return best;
    } finally {
      painter.dispose();
    }
  }
}
