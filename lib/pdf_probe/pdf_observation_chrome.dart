import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'pdf_offline_probe_view.dart';
import 'pdf_probe_models.dart';

/// Warm paper colors for the isolated observation host.
///
/// The production reader theme stays untouched. This palette only dresses
/// the probe so the PDF page reads as paper instead of a debug console.
abstract final class PdfReadingPalette {
  static const paper = Color(0xFFF4F0E6);
  static const card = Color(0xFFFFFDFB);
  static const ink = Color(0xFF2C2824);
  static const quiet = Color(0xFF8A8178);
  static const faint = Color(0xFFA3988C);
  static const line = Color(0x14000000);
  static const highlight = Color(0xCCE8D4A4);
  static const handle = Color(0xFF8A7355);
  static const shadow = Color(0x1F3C3428);
}

const SystemUiOverlayStyle pdfObservationOverlay = SystemUiOverlayStyle(
  statusBarColor: Color(0x00000000),
  statusBarIconBrightness: Brightness.dark,
  statusBarBrightness: Brightness.light,
  systemNavigationBarColor: PdfReadingPalette.paper,
  systemNavigationBarIconBrightness: Brightness.dark,
  systemNavigationBarDividerColor: Color(0x00000000),
);

ThemeData pdfObservationTheme() {
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    platform: TargetPlatform.iOS,
    scaffoldBackgroundColor: PdfReadingPalette.paper,
    splashFactory: NoSplash.splashFactory,
    highlightColor: const Color(0x00000000),
    dividerColor: PdfReadingPalette.line,
    fontFamilyFallback: const ['.SF Pro Text', '.SF UI Text', 'PingFang SC'],
    colorScheme:
        ColorScheme.fromSeed(
          seedColor: PdfReadingPalette.handle,
          brightness: Brightness.light,
        ).copyWith(
          primary: PdfReadingPalette.ink,
          onPrimary: PdfReadingPalette.card,
          surface: PdfReadingPalette.paper,
          onSurface: PdfReadingPalette.ink,
        ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: PdfReadingPalette.ink),
    ),
    textSelectionTheme: const TextSelectionThemeData(
      selectionColor: PdfReadingPalette.highlight,
      selectionHandleColor: PdfReadingPalette.handle,
    ),
    cupertinoOverrideTheme: const CupertinoThemeData(
      brightness: Brightness.light,
      primaryColor: PdfReadingPalette.ink,
      selectionHandleColor: PdfReadingPalette.handle,
    ),
  );
}

/// Notes the reading card may show. Zoom dumps, fingerprints, and any
/// wording that contains 「原句已恢复」 stay off this list.
const Set<String> readerFacingNotes = {
  '已经翻页，旧偏移不能当作回位通过',
  '方向或尺寸已变，旧偏移不能当作回位通过',
  '页面或方向已变，旧偏移不能当作回位通过',
  '没有有效恢复计划',
  '离开时选区还没落定，不能装回',
  '离开后选区已更新，这次离开不能装回当前会话',
  '不是最近一次离开记录，不能装回',
  '这次离开已经用过，不能再装回',
  '这次离开不能装回当前会话',
  '不是当前打开实例的离开记录',
};

/// Public selection cannot prove the page, so the success claim stays off
/// every probe surface, including the record sheet.
String? displayVerdictLabel(RestoreVerdict? verdict) {
  if (verdict == null || verdict == RestoreVerdict.selectionRestored) {
    return null;
  }
  return restoreVerdictLabel(verdict);
}

String? readerFacingNote(String? note) {
  if (note == null || note.contains('原句已恢复')) return null;
  if (!readerFacingNotes.contains(note)) return null;
  return note;
}

String? labNote(String? note) {
  if (note == null || note.isEmpty || note.contains('原句已恢复')) return null;
  return note;
}

class PdfReadingStatus {
  const PdfReadingStatus({required this.primary, this.secondary});

  final String primary;
  final String? secondary;

  int get lineCount => secondary == null ? 1 : 2;
}

/// Calm status for the page. At most two lines. Lab copy is omitted.
PdfReadingStatus? composePdfReadingStatus({
  required LocateDecision? decision,
  required RestoreVerdict? verdict,
  required String? note,
}) {
  final lines = <String>[];
  void add(String? line) {
    if (line == null || line.isEmpty || lines.contains(line)) return;
    if (line.contains('原句已恢复')) return;
    lines.add(line);
  }

  add(displayVerdictLabel(verdict));
  if (decision is LocateRejected) add(locateFailureLabel(decision.failure));
  add(readerFacingNote(note));
  if (lines.isEmpty) return null;
  return PdfReadingStatus(
    primary: lines.first,
    secondary: lines.length > 1 ? lines[1] : null,
  );
}

double estimatedStatusCardHeight(int lineCount) {
  return lineCount <= 1 ? 88 : 132;
}

/// Bottom is the resting place. The card moves above the sentence when the
/// bottom slot would cover it.
bool dockStatusCardOnTop({
  required Rect? selection,
  required Size viewport,
  required int lineCount,
}) {
  if (selection == null || selection.isEmpty || viewport.isEmpty) return false;
  final cardHeight = estimatedStatusCardHeight(lineCount);
  const bottomMargin = 12.0;
  const topMargin = 46.0;
  const gap = 10.0;
  final bottom = Rect.fromLTWH(
    0,
    viewport.height - bottomMargin - cardHeight,
    viewport.width,
    cardHeight,
  );
  final top = Rect.fromLTWH(0, topMargin, viewport.width, cardHeight);
  final padded = selection.inflate(gap);
  final bottomHits = bottom.overlaps(padded);
  if (!bottomHits) return false;
  if (!top.overlaps(padded)) return true;
  return selection.center.dy >= viewport.height / 2;
}

Rect? selectionInPageSpace({
  required Rect? globalSelection,
  required Offset pageOrigin,
}) {
  if (globalSelection == null) return null;
  return globalSelection.shift(-pageOrigin);
}

/// One extracted PDF line. [bounds] uses the text extractor's top-left origin,
/// in PDF points. [pageIndex] is zero-based.
class ProbeGlyphLine {
  const ProbeGlyphLine({
    required this.pageIndex,
    required this.text,
    required this.bounds,
  });

  final int pageIndex;
  final String text;
  final Rect bounds;
}

class ProbeSentence {
  const ProbeSentence({required this.text, required this.lines});

  final String text;
  final List<ProbeGlyphLine> lines;
}

String _flat(String value) => value.replaceAll(RegExp(r'\s+'), ' ').trim();

bool _endsSentence(String text) {
  final trimmed = text.trimRight();
  if (trimmed.isEmpty) return false;
  final last = trimmed.codeUnitAt(trimmed.length - 1);
  return last == 0x2e || last == 0x21 || last == 0x3f;
}

/// The sentence a selection belongs to.
///
/// A short selection inside one line expands to that sentence. A selection
/// that already covers whole lines keeps those lines, so the wash matches
/// the text the viewer actually reported.
ProbeSentence? sentenceForSelection({
  required String? selectedText,
  required List<ProbeGlyphLine> lines,
  int? preferredPageIndex,
  Rect? selectionInPage,
  Rect Function(ProbeGlyphLine line)? toLocal,
}) {
  final selected = _flat(selectedText ?? '');
  if (selected.isEmpty || lines.isEmpty) return null;

  final covered = <int>[];
  for (var i = 0; i < lines.length; i += 1) {
    final line = _flat(lines[i].text);
    if (line.isEmpty) continue;
    if (selected.contains(line) && selected.length > line.length) {
      covered.add(i);
    }
  }
  if (covered.isNotEmpty) {
    final run = _contiguousRun(covered, lines, preferredPageIndex);
    return _sentenceFrom(lines, run.first, run.last, expand: false);
  }

  final hits = <int>[];
  for (var i = 0; i < lines.length; i += 1) {
    final line = _flat(lines[i].text);
    if (line.isNotEmpty && line.contains(selected)) hits.add(i);
  }
  if (hits.isEmpty) return null;
  final index = _bestHit(
    hits: hits,
    lines: lines,
    preferredPageIndex: preferredPageIndex,
    selectionInPage: selectionInPage,
    toLocal: toLocal,
  );
  return _sentenceFrom(lines, index, index, expand: true);
}

List<int> _contiguousRun(
  List<int> indexes,
  List<ProbeGlyphLine> lines,
  int? preferredPageIndex,
) {
  final runs = <List<int>>[];
  var current = <int>[indexes.first];
  for (var i = 1; i < indexes.length; i += 1) {
    final previous = indexes[i - 1];
    final next = indexes[i];
    if (next == previous + 1 &&
        lines[next].pageIndex == lines[previous].pageIndex) {
      current.add(next);
    } else {
      runs.add(current);
      current = <int>[next];
    }
  }
  runs.add(current);
  if (preferredPageIndex == null) return runs.first;
  for (final run in runs) {
    if (lines[run.first].pageIndex == preferredPageIndex) return run;
  }
  return runs.first;
}

int _bestHit({
  required List<int> hits,
  required List<ProbeGlyphLine> lines,
  required int? preferredPageIndex,
  required Rect? selectionInPage,
  required Rect Function(ProbeGlyphLine line)? toLocal,
}) {
  if (selectionInPage != null && toLocal != null) {
    int? best;
    var bestArea = -1.0;
    for (final index in hits) {
      final overlap = toLocal(lines[index]).intersect(selectionInPage);
      final area = overlap.isEmpty ? 0.0 : overlap.width * overlap.height;
      if (area > bestArea) {
        bestArea = area;
        best = index;
      }
    }
    if (best != null && bestArea > 0) return best;
  }
  if (preferredPageIndex != null) {
    for (final index in hits) {
      if (lines[index].pageIndex == preferredPageIndex) return index;
    }
  }
  return hits.first;
}

ProbeSentence _sentenceFrom(
  List<ProbeGlyphLine> lines,
  int start,
  int end, {
  required bool expand,
}) {
  final page = lines[start].pageIndex;
  if (expand) {
    while (start > 0 &&
        lines[start - 1].pageIndex == page &&
        !_endsSentence(lines[start - 1].text)) {
      start -= 1;
    }
    while (end + 1 < lines.length &&
        lines[end].pageIndex == page &&
        !_endsSentence(lines[end].text)) {
      end += 1;
    }
  }
  final span = lines.sublist(start, end + 1);
  return ProbeSentence(
    text: span.map((line) => _flat(line.text)).join(' '),
    lines: span,
  );
}

/// Maps a top-left PDF-point rect into the viewer at zoom 1 fit-width.
///
/// [scrollX] and [scrollY] are the viewer's content offset. [zoom] scales
/// the result about the viewer origin, which matches the leave viewport of
/// zoom 1 and is the continuous-layout fit used by this probe.
Rect viewerLocalRectForPdfBounds({
  required Rect pdfBounds,
  required int pageIndex,
  required Size pdfPageSize,
  required double viewportWidth,
  required double zoom,
  required double scrollX,
  required double scrollY,
  double pageSpacing = 0,
}) {
  if (pdfPageSize.width <= 0 ||
      pdfPageSize.height <= 0 ||
      viewportWidth <= 0 ||
      zoom <= 0) {
    return Rect.zero;
  }
  final fit = viewportWidth / pdfPageSize.width;
  final renderedHeight = pdfPageSize.height * fit;
  final pageTop = pageIndex * (renderedHeight + pageSpacing);
  return Rect.fromLTWH(
    (pdfBounds.left * fit - scrollX) * zoom,
    (pageTop + pdfBounds.top * fit - scrollY) * zoom,
    pdfBounds.width * fit * zoom,
    pdfBounds.height * fit * zoom,
  );
}

class ProbeSelectionChrome {
  const ProbeSelectionChrome({
    required this.washes,
    required this.startHandle,
    required this.endHandle,
  });

  final List<Rect> washes;
  final Rect startHandle;
  final Rect endHandle;
}

double huggingHandleDiameter(Rect line) {
  return (line.height * 0.7).clamp(6.0, 11.0);
}

/// Handles sit on the vertical middle of the first and last lines, so a
/// 16px handle drawn under the glyph box cannot land on the next line.
ProbeSelectionChrome? selectionChromeFor({required List<Rect> lineRects}) {
  if (lineRects.isEmpty) return null;
  final first = lineRects.first;
  final last = lineRects.last;
  if (first.height <= 0 || last.height <= 0) return null;
  Rect handle(Rect line, double x) {
    final diameter = huggingHandleDiameter(line);
    return Rect.fromCenter(
      center: Offset(x, line.center.dy),
      width: diameter,
      height: diameter,
    );
  }

  return ProbeSelectionChrome(
    washes: lineRects,
    startHandle: handle(first, first.left),
    endHandle: handle(last, last.right),
  );
}

Rect? unionRects(List<Rect> rects) {
  if (rects.isEmpty) return null;
  var union = rects.first;
  for (final rect in rects.skip(1)) {
    union = union.expandToInclude(rect);
  }
  return union;
}

/// Full-page reading surface. The PDF is the page; status floats above it.
class PdfReadingSurface extends StatelessWidget {
  const PdfReadingSurface({
    super.key,
    required this.page,
    required this.status,
    required this.selectionInPage,
    required this.onFinish,
    required this.onOpenRecord,
    this.selectionWash,
  });

  final Widget page;
  final PdfReadingStatus? status;
  final Rect? selectionInPage;
  final VoidCallback onFinish;
  final VoidCallback onOpenRecord;
  final Widget? selectionWash;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = Size(constraints.maxWidth, constraints.maxHeight);
        final onTop = dockStatusCardOnTop(
          selection: selectionInPage,
          viewport: viewport,
          lineCount: status?.lineCount ?? 1,
        );
        return Stack(
          children: [
            Positioned.fill(
              child: KeyedSubtree(
                key: const Key('pdf-observation-page'),
                child: page,
              ),
            ),
            if (selectionWash != null)
              Positioned.fill(child: IgnorePointer(child: selectionWash)),
            Positioned(top: 0, right: 2, child: _recordButton()),
            if (status != null)
              Positioned(
                left: 0,
                right: 0,
                top: onTop ? 46 : null,
                bottom: onTop ? null : 12,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Align(
                    alignment: Alignment.center,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: _StatusCard(status: status!, onFinish: onFinish),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _recordButton() {
    return TextButton(
      key: const Key('pdf-observation-record'),
      onPressed: onOpenRecord,
      style: TextButton.styleFrom(
        foregroundColor: const Color(0xFF6E655C),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        minimumSize: const Size(48, 40),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w400,
          letterSpacing: 0.6,
        ),
      ),
      child: const Text('记录', semanticsLabel: '观察记录'),
    );
  }
}

/// Pale gold sentence wash with handles that stay inside the line.
class PdfSentenceWash extends StatelessWidget {
  const PdfSentenceWash({super.key, required this.chrome});

  final ProbeSelectionChrome chrome;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.topLeft,
      children: [
        for (var i = 0; i < chrome.washes.length; i += 1)
          Positioned.fromRect(
            key: Key('pdf-sentence-line-$i'),
            rect: chrome.washes[i],
            child: const ColoredBox(color: PdfReadingPalette.highlight),
          ),
        Positioned.fromRect(
          key: const Key('pdf-sentence-start-handle'),
          rect: chrome.startHandle,
          child: const DecoratedBox(
            decoration: BoxDecoration(
              color: PdfReadingPalette.handle,
              shape: BoxShape.circle,
            ),
          ),
        ),
        Positioned.fromRect(
          key: const Key('pdf-sentence-end-handle'),
          rect: chrome.endHandle,
          child: const DecoratedBox(
            decoration: BoxDecoration(
              color: PdfReadingPalette.handle,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ],
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.status, required this.onFinish});

  final PdfReadingStatus status;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) {
    final single = status.secondary == null;
    return DecoratedBox(
      key: const Key('pdf-observation-card'),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: PdfReadingPalette.shadow,
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: PdfReadingPalette.card,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            single ? 14 : 12,
            6,
            single ? 14 : 8,
          ),
          child: Row(
            crossAxisAlignment: single
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      status.primary,
                      key: const Key('pdf-observation-status'),
                      style: const TextStyle(
                        color: PdfReadingPalette.ink,
                        fontSize: 16,
                        height: 1.45,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                    if (status.secondary != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        status.secondary!,
                        style: const TextStyle(
                          color: PdfReadingPalette.quiet,
                          fontSize: 13,
                          height: 1.4,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              TextButton(
                key: const Key('pdf-observation-finish'),
                onPressed: onFinish,
                style: TextButton.styleFrom(
                  foregroundColor: PdfReadingPalette.ink,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  minimumSize: const Size(44, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.4,
                  ),
                ),
                child: const Text('完成'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _decisionLine(LocateDecision? decision) {
  if (decision is LocateRejected) return locateFailureLabel(decision.failure);
  if (decision is LocateCommitted) return '锚点已由夹具页证据提交';
  return '尚未形成可提交锚点';
}

/// Secondary record. Leave, reopen, and dismiss stay here, with the lab
/// facts that used to fill the lower third of the page.
class PdfObservationRecordSheet extends StatelessWidget {
  const PdfObservationRecordSheet({
    super.key,
    required this.fingerprint,
    required this.controllerPageNumber,
    required this.decision,
    required this.verdict,
    required this.note,
    required this.leave,
    required this.onLeave,
    required this.onReopen,
    required this.onDismiss,
  });

  final String? fingerprint;
  final int controllerPageNumber;
  final LocateDecision? decision;
  final RestoreVerdict? verdict;
  final String? note;
  final PdfViewport? leave;
  final VoidCallback onLeave;
  final VoidCallback onReopen;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final verdictLabel = displayVerdictLabel(verdict);
    final shownNote = labNote(note);
    final recorded = leave;
    final leaveLine = recorded == null
        ? null
        : '离开时 zoom ${recorded.zoom} '
              'x ${recorded.scrollX} y ${recorded.scrollY}';
    final quiet = <String>[
      '离线定位状态，不是生成解释',
      '合成测试 PDF。公开选区接口不能证明所在页，这里只显示拒绝原因。',
      fingerprint == null ? '正在计算本地指纹' : '本地指纹 $fingerprint',
      '控制器当前页观察值 $controllerPageNumber，不是页证据',
      _decisionLine(decision),
      ?verdictLabel,
      ?leaveLine,
      ?shownNote,
    ];
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 10, 24, 18 + bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Center(
              child: SizedBox(
                width: 36,
                height: 4,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Color(0xFFE4D9C8),
                    borderRadius: BorderRadius.all(Radius.circular(2)),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              '观察记录',
              style: TextStyle(
                color: PdfReadingPalette.faint,
                fontSize: 12,
                height: 1.2,
                letterSpacing: 1.8,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 6),
            _action(
              key: const Key('pdf-observation-leave'),
              label: '记录离开',
              onPressed: onLeave,
            ),
            _action(
              key: const Key('pdf-observation-reopen'),
              label: '重开轨迹',
              onPressed: onReopen,
            ),
            _action(
              key: const Key('pdf-observation-dismiss'),
              label: '关闭',
              onPressed: onDismiss,
            ),
            const SizedBox(height: 8),
            const Divider(
              height: 1,
              thickness: 1,
              color: PdfReadingPalette.line,
            ),
            const SizedBox(height: 12),
            for (final line in quiet)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  line,
                  style: const TextStyle(
                    color: PdfReadingPalette.quiet,
                    fontSize: 13,
                    height: 1.5,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _action({
    required Key key,
    required String label,
    required VoidCallback onPressed,
  }) {
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton(
        key: key,
        onPressed: onPressed,
        style: TextButton.styleFrom(
          foregroundColor: PdfReadingPalette.ink,
          padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 6),
          minimumSize: const Size(44, 40),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          alignment: Alignment.centerLeft,
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w400,
            letterSpacing: 0.2,
          ),
        ),
        child: Text(label),
      ),
    );
  }
}
