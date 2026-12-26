import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart' show ReorderableListView;

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import 'scan_page_tile.dart';

/// Preview confirmation sheet after selecting photos from the system picker (`P1`:
/// `从相册选取 -> 调系统选择器，选择后预览`). Lets the user inspect thumbnails,
/// remove unwanted pages, or cancel safely back to the bookshelf before OCR runs.
class PhotoSelectionPreviewSheet extends StatefulWidget {
  const PhotoSelectionPreviewSheet({
    required this.initialPaths,
    this.append = false,
    this.notice,
    super.key,
  });

  final List<String> initialPaths;
  final bool append;
  final String? notice;

  static Future<List<String>?> show({
    required BuildContext context,
    required List<String> initialPaths,
    bool append = false,
    String? notice,
  }) {
    return LingferBottomSheetShell.show<List<String>>(
      context: context,
      useRootNavigator: true,
      builder: (_) => PhotoSelectionPreviewSheet(
        initialPaths: initialPaths,
        append: append,
        notice: notice,
      ),
    );
  }

  @override
  State<PhotoSelectionPreviewSheet> createState() =>
      _PhotoSelectionPreviewSheetState();
}

class _PhotoSelectionPreviewSheetState
    extends State<PhotoSelectionPreviewSheet> {
  late final _pages = widget.initialPaths.indexed.toList();
  final _strip = ScrollController();
  bool _finished = false;

  @override
  void dispose() {
    _strip.dispose();
    super.dispose();
  }

  void _finish({bool confirm = false}) {
    if (_finished || ModalRoute.of(context)?.isCurrent == false) return;
    _finished = true;
    if (confirm) HapticFeedback.mediumImpact();
    Navigator.of(context).pop(
      confirm ? List<String>.unmodifiable(_pages.map((item) => item.$2)) : null,
    );
  }

  void _move(int from, int to, {bool buttons = false}) {
    if (_finished ||
        from == to ||
        from < 0 ||
        from >= _pages.length ||
        to < 0 ||
        to >= _pages.length) {
      return;
    }
    HapticFeedback.selectionClick();
    setState(() => _pages.insert(to, _pages.removeAt(from)));
    if (!buttons || !_strip.hasClients) return;
    final view = _strip.position;
    final left = to * 130.0;
    final right = left + 118 - view.viewportDimension;
    final offset = right > view.pixels
        ? right
        : left < view.pixels
        ? left
        : view.pixels;
    final result = offset.clamp(0.0, view.maxScrollExtent);
    if (MediaQuery.disableAnimationsOf(context)) {
      _strip.jumpTo(result);
    } else {
      _strip.animateTo(
        result,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    }
  }

  Widget _description(LingferPalette palette) {
    final style = TextStyle(
      color: palette.inkSecondary,
      fontSize: LingferTokens.fontSizeCaption,
      height: 1.45,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.append
              ? LingferShelfStrings.appendPreview(_pages.length)
              : LingferStrings.photoPreviewCountSummary(_pages.length),
          style: style,
        ),
        if (_pages.length > 1)
          Text(LingferShelfStrings.orderPhotos, style: style),
        if (widget.notice != null) ...[
          const SizedBox(height: LingferTokens.space4),
          Text(widget.notice!, style: style),
        ],
      ],
    );
  }

  void _removeAt(int index) {
    if (_finished || index < 0 || index >= _pages.length) return;
    HapticFeedback.lightImpact();
    setState(() => _pages.removeAt(index));
    if (_pages.isEmpty && mounted) {
      _finish();
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);

    return LingferBottomSheetShell(
      key: const Key('p1_photo_preview_sheet'),
      title: LingferStrings.photoPreviewTitle,
      maxHeightFactor: 0.92,
      trailing: CupertinoButton(
        padding: EdgeInsets.zero,
        minimumSize: const Size.square(48),
        onPressed: _finish,
        child: Text(
          LingferStrings.cancel,
          style: TextStyle(
            color: palette.inkSecondary,
            fontSize: LingferTokens.fontSizeCaption + 1,
          ),
        ),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _description(palette),
            const SizedBox(height: LingferTokens.space16),
            SizedBox(
              height: _pages.length > 1 ? 212 : 164,
              child: ReorderableListView.builder(
                scrollController: _strip,
                scrollDirection: Axis.horizontal,
                buildDefaultDragHandles: false,
                itemExtent: 130,
                padding: EdgeInsets.zero,
                itemCount: _pages.length,
                onReorder: (from, to) => _move(from, to > from ? to - 1 : to),
                itemBuilder: (context, index) {
                  final item = _pages[index];
                  return ScanPageTile(
                    key: ValueKey(item.$1),
                    path: item.$2,
                    index: index,
                    count: _pages.length,
                    onRemove: () => _removeAt(index),
                    onMove: (to) => _move(index, to, buttons: true),
                  );
                },
              ),
            ),
            const SizedBox(height: LingferTokens.space12),
            LingferPrimaryButton(
              key: const Key('p1_photo_preview_confirm'),
              label: widget.append
                  ? LingferShelfStrings.appendConfirm(_pages.length)
                  : LingferStrings.photoPreviewConfirmAction(_pages.length),
              onPressed: _pages.isEmpty ? null : () => _finish(confirm: true),
            ),
          ],
        ),
      ),
    );
  }
}
