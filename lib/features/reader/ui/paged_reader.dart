import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show IconButton;

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../settings/data/reading_prefs.dart';
import '../domain/reader_location.dart';
import '../domain/reader_session_controller.dart';
import 'reader_body_style.dart';
import 'reader_page_layout.dart';

/// Horizontal turns for reflowable text. The source offset survives resize.
/// Only the current page and its immediate neighbors are laid out.
class PagedReader extends StatefulWidget {
  const PagedReader({
    required this.window,
    required this.prefs,
    required this.showInlineZh,
    required this.location,
    required this.selectionActive,
    required this.onPage,
    required this.buildSlice,
    required this.onCenter,
    required this.onDrag,
    required this.onDismissToolbar,
    super.key,
  });

  final ReaderWindowData window;
  final ReadingPrefs prefs;
  final ReaderLocation location;
  final bool showInlineZh, selectionActive;
  final ValueChanged<ReaderPage> onPage;
  final Widget Function(ReaderSlice) buildSlice;
  final VoidCallback onCenter;
  final VoidCallback? onDismissToolbar;
  final ValueChanged<bool>? onDrag;

  @override
  State<PagedReader> createState() => _PagedReaderState();
}

class _PagedReaderState extends State<PagedReader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _turn = AnimationController(
    vsync: this,
    lowerBound: -1,
    upperBound: 1,
    value: 0,
  );
  late ReaderPoint _anchor;
  final _earlier = <ReaderPage>[], _later = <ReaderPage>[];
  ReaderPage? _current, _previous, _next, _arriving;
  Object? _signature;
  (int, int)? _range;
  double _width = 1, _drag = 0;
  bool _dragging = false, _edge = false;
  int _layoutGeneration = 0;

  @override
  void initState() {
    super.initState();
    final p = widget.location.paragraph;
    _anchor = (
      index: p.index,
      offset: widget.location.offset.clamp(
        0,
        math.max(0, p.content.length - 1),
      ),
    );
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  void _plan(BoxConstraints bounds, double top, double bottom) {
    final prefs = widget.prefs;
    final width = math.max(1.0, bounds.maxWidth - 2 * prefs.readerMargin);
    final height = math.max(1.0, bounds.maxHeight - top - bottom);
    final style = readerBodyStyle(
      context,
      fontSize: prefs.readerFontSize,
      glossed: widget.showInlineZh,
      lineSpacingDelta: prefs.lineSpacingDelta,
    );
    final scaler = MediaQuery.textScalerOf(context);
    final locale = Localizations.maybeLocaleOf(context);
    final w = widget.window;
    final signature = (
      width,
      height,
      style,
      scaler,
      locale,
      widget.showInlineZh,
    );
    final range = (w.firstIndex, w.lastIndex);
    if (_signature == signature && _current != null && range == _range) return;
    if (range != _range) {
      _range = range;
      // Book windows move before the reader reaches their edges. Retain
      // measured page boundaries for pages still in the in-memory window.
      bool outside(ReaderPage page) =>
          page.start.index < w.firstIndex ||
          page.slices.last.paragraph.index > w.lastIndex;
      _earlier.removeWhere(outside);
      _later.removeWhere(outside);
      if (_current != null && outside(_current!)) _current = null;
    }
    if (_signature != signature) {
      _signature = signature;
      _layoutGeneration++;
      _earlier.clear();
      _later.clear();
      _current = null;
      _arriving = null;
      _turn.stop();
      if (_turn.value != 0) _turn.value = 0;
      if (_dragging) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_dragging) widget.onDrag?.call(false);
        });
      }
      _dragging = false;
    }
    final layout = ReaderPageLayout(
      width: width,
      height: height,
      style: style,
      scaler: scaler,
      locale: locale,
      glossHeadroom: widget.showInlineZh ? readerGlossHeadroom(scaler) : 0,
    );
    final forced = _arriving;
    _arriving = null;
    final page = _current ??= forced ?? layout.forward(w, _anchor);
    if (page == null) return;
    _previous = _earlier.isNotEmpty
        ? _earlier.last
        : layout.backward(w, page.start);
    _next = _later.isNotEmpty ? _later.last : layout.forward(w, page.after);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && identical(page, _current)) widget.onPage(page);
    });
  }

  void _start(DragStartDetails d) {
    if (_edge || widget.selectionActive || _turn.isAnimating) return;
    _drag = 0;
    _dragging = true;
    widget.onDrag?.call(true);
    widget.onDismissToolbar?.call();
  }

  void _dragBy(DragUpdateDetails details) {
    if (!_dragging || widget.selectionActive) return;
    _drag += details.delta.dx;
    final blocked = (_drag.isNegative ? _next : _previous) == null;
    if (MediaQuery.disableAnimationsOf(context)) return;
    _turn.value = (_drag / _width * (blocked ? 0.12 : 1.0)).clamp(-1.0, 1.0);
  }

  void _end(DragEndDetails details) {
    if (!_dragging) return;
    final v = details.velocity.pixelsPerSecond.dx;
    final delta = v.abs() > 520 && _drag.abs() > 12 ? v : _drag;
    final turn =
        _drag.abs() > _width * .22 || (v.abs() > 520 && _drag.abs() > 12);
    _finish(turn ? delta.sign.toInt() : 0);
  }

  void _remember(List<ReaderPage> list, ReaderPage page) {
    list.add(page);
    if (list.length > 16) list.removeAt(0);
  }

  /// Negative is a left swipe, positive a right swipe, zero springs back.
  Future<void> _finish(int direction) async {
    if (_turn.isAnimating || !mounted) return;
    final generation = _layoutGeneration;
    final dragging = _dragging;
    _dragging = false;
    final candidate = direction < 0 ? _next : _previous;
    if (widget.selectionActive || candidate == null) direction = 0;
    if (!MediaQuery.disableAnimationsOf(context)) {
      try {
        await _turn
            .animateTo(
              direction.toDouble(),
              duration: const Duration(milliseconds: 185),
              curve: Curves.easeOutCubic,
            )
            .orCancel;
      } on TickerCanceled {
        if (mounted && dragging) widget.onDrag?.call(false);
        return;
      }
    }
    if (!mounted || generation != _layoutGeneration) return;
    if (dragging) widget.onDrag?.call(false);
    _turn.value = 0;
    final page = _current;
    if (direction == 0 ||
        page == null ||
        candidate == null ||
        widget.selectionActive) {
      return;
    }
    widget.onDismissToolbar?.call();
    setState(() {
      if (direction < 0) {
        _remember(_earlier, page);
        if (_later.isNotEmpty) _later.removeLast();
      } else {
        _remember(_later, page);
        if (_earlier.isNotEmpty) _earlier.removeLast();
      }
      _anchor = candidate.start;
      _current = null;
      _arriving = candidate;
    });
  }

  Widget _page(ReaderPage page, double top) {
    final pad = widget.prefs.readerMargin;
    return SingleChildScrollView(
      key: ValueKey(page.start),
      primary: false,
      padding: EdgeInsets.fromLTRB(pad, top, pad, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < page.slices.length; i++) ...[
            if (i > 0) const SizedBox(height: ReaderPageLayout.paragraphGap),
            widget.buildSlice(page.slices[i]),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    return LayoutBuilder(
      builder: (context, bounds) {
        final top = bounds.maxHeight < 460 ? 12.0 : 22.0;
        const bottom = 48.0;
        _width = math.max(1.0, bounds.maxWidth);
        _plan(bounds, top, bottom);
        final page = _current;
        if (page == null) {
          return const Center(child: CupertinoActivityIndicator());
        }
        final previous = _previous != null && !widget.selectionActive
            ? () => _finish(1)
            : null;
        final next = _next != null && !widget.selectionActive
            ? () => _finish(-1)
            : null;
        final w = widget.window;
        final title =
            w.chapters
                .where((c) => c.id == page.slices.first.paragraph.chapterId)
                .firstOrNull
                ?.title ??
            w.book.title;
        final end = page.isLast(w.totalBookParagraphs);
        final label = end
            ? (w.book.sourceType == 'catalog' ? '已读完本版内容' : '已读完本书')
            : title;
        Widget? incomingLeft, incomingRight;
        Widget preview(ReaderPage page) => IgnorePointer(
          child: ExcludeSemantics(
            child: SelectionContainer.disabled(child: _page(page, top)),
          ),
        );
        return Listener(
          onPointerCancel: (_) {
            if (_dragging) _finish(0);
          },
          onPointerDown: (e) => _edge =
              e.position.dx < 18 ||
              e.position.dx > MediaQuery.sizeOf(context).width - 18,
          child: Semantics(
            onScrollLeft: next,
            onScrollRight: previous,
            child: GestureDetector(
              key: const Key('reader_horizontal_pages'),
              behavior: HitTestBehavior.translucent,
              onTap: widget.onCenter,
              onHorizontalDragStart: widget.selectionActive ? null : _start,
              onHorizontalDragUpdate: widget.selectionActive ? null : _dragBy,
              onHorizontalDragEnd: widget.selectionActive ? null : _end,
              onHorizontalDragCancel: () {
                if (_dragging) _finish(0);
              },
              child: Column(
                children: [
                  Expanded(
                    child: ClipRect(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          AnimatedBuilder(
                            animation: _turn,
                            child: _page(page, top),
                            builder: (context, child) {
                              final shift = reduce ? 0.0 : _turn.value;
                              final incoming = shift < 0 ? _next : _previous;
                              return Stack(
                                fit: StackFit.expand,
                                children: [
                                  Transform.translate(
                                    offset: Offset(shift * _width, 0),
                                    child: child,
                                  ),
                                  if (shift != 0 && incoming != null)
                                    Transform.translate(
                                      offset: Offset(
                                        (shift - shift.sign) * _width,
                                        0,
                                      ),
                                      child: shift < 0
                                          ? (incomingLeft ??= preview(incoming))
                                          : (incomingRight ??= preview(
                                              incoming,
                                            )),
                                    ),
                                ],
                              );
                            },
                          ),
                          if (!widget.selectionActive)
                            for (final side in [-1, 1])
                              Positioned(
                                top: 0,
                                bottom: 0,
                                left: side < 0 ? 0 : null,
                                right: side > 0 ? 0 : null,
                                width: widget.prefs.readerMargin,
                                child: GestureDetector(
                                  key: Key(
                                    side < 0
                                        ? 'reader_margin_previous'
                                        : 'reader_margin_next',
                                  ),
                                  behavior: HitTestBehavior.opaque,
                                  excludeFromSemantics: true,
                                  onTap: side < 0 ? previous : next,
                                ),
                              ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(
                    height: bottom,
                    child: SelectionContainer.disabled(
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: '上一页',
                            onPressed: previous,
                            icon: const Icon(
                              CupertinoIcons.chevron_left,
                              size: 17,
                            ),
                          ),
                          Expanded(
                            child: Text(
                              label,
                              maxLines: 1,
                              textAlign: TextAlign.center,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: end
                                    ? palette.brand
                                    : palette.inkSecondary,
                                fontSize: LingferTokens.fontSizeCaption,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: '下一页',
                            onPressed: next,
                            icon: const Icon(
                              CupertinoIcons.chevron_right,
                              size: 17,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
