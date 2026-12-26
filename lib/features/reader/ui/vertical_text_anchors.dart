import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import '../../../core/db/app_database.dart';
import '../domain/reader_location.dart';

/// Reads actual line coordinates from mounted Text widgets only. Keys are
/// discarded along with their SQLite window, never kept for the whole book.
class VerticalTextAnchors {
  final viewport = GlobalKey();
  final _keys = <String, GlobalKey>{};
  GlobalKey keyFor(String id) => _keys.putIfAbsent(id, () => GlobalKey());
  void retain(Set<String> ids) =>
      _keys.removeWhere((key, _) => !ids.contains(key));

  (RenderParagraph, double, BuildContext)? _geometry(String id) {
    final node = _keys[id]?.currentContext;
    RenderObject? text = node?.findRenderObject();
    // SelectionArea wraps selectable text in pointer/semantics render boxes.
    // The actual paragraph owns the shaped-glyph coordinate system.
    while (text is RenderProxyBox) {
      text = text.child;
    }
    final frame = viewport.currentContext?.findRenderObject();
    if (node == null ||
        text is! RenderParagraph ||
        !text.attached ||
        !text.hasSize ||
        frame is! RenderBox ||
        !frame.attached ||
        !frame.hasSize) {
      return null;
    }
    final y =
        text.localToGlobal(Offset.zero).dy -
        frame.localToGlobal(Offset.zero).dy;
    if (!y.isFinite) return null;
    return (text, y, node);
  }

  int offsetFor(Paragraph paragraph) {
    final geometry = _geometry(paragraph.id);
    if (geometry == null || geometry.$2 >= 0 || paragraph.content.isEmpty) {
      return 0;
    }
    final (render, y, _) = geometry;
    final dy = (-y + 1).clamp(0.0, render.size.height);
    return render
        .getPositionForOffset(Offset(0, dy))
        .offset
        .clamp(0, paragraph.content.length - 1);
  }

  void restore(ReaderLocation location) {
    final geometry = _geometry(location.paragraph.id);
    if (geometry == null || location.paragraph.content.isEmpty) return;
    final (render, y, context) = geometry;
    final position = Scrollable.maybeOf(context)?.position;
    if (position == null || !position.hasContentDimensions) return;
    final offset = location.offset.clamp(
      0,
      location.paragraph.content.length - 1,
    );
    final line = render
        .getOffsetForCaret(TextPosition(offset: offset), Rect.zero)
        .dy;
    final target = position.pixels + y + line;
    // Leave the first line's gloss and the book's opening inset visible.
    if (line < 1 && y >= 0) return;
    if (target.isFinite && (target - position.pixels).abs() > 1) {
      position.jumpTo(
        target.clamp(position.minScrollExtent, position.maxScrollExtent),
      );
    }
  }
}
