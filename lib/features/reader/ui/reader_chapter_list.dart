import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show IconButton, ListTile;
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/app_database.dart';
import '../domain/reader_chapter_index.dart';

class ReaderChapterList extends StatefulWidget {
  const ReaderChapterList({
    required this.chapters,
    required this.currentId,
    required this.onChapter,
    required this.shortcuts,
    super.key,
  });

  final List<Chapter> chapters;
  final String currentId;
  final ValueChanged<int> onChapter;
  final List<Widget> shortcuts;

  @override
  State<ReaderChapterList> createState() => _ReaderChapterListState();
}

class _ReaderChapterListState extends State<ReaderChapterList> {
  final _search = TextEditingController();
  final _positions = ItemScrollController();
  late ReaderChapterIndex _index;
  late List<int> _matches;
  late int _selected;
  bool get _long => widget.chapters.length >= 12;
  int get _before => _search.text.trim().isEmpty ? widget.shortcuts.length : 0;

  @override
  void initState() {
    super.initState();
    _reset();
  }

  @override
  void didUpdateWidget(ReaderChapterList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.chapters, oldWidget.chapters) ||
        widget.currentId != oldWidget.currentId) {
      _reset();
    }
  }

  void _reset() {
    _selected = widget.chapters.indexWhere((c) => c.id == widget.currentId);
    _index = ReaderChapterIndex(widget.chapters.map((c) => c.title));
    if (!_long) _search.clear();
    _matches = _index.match(_search.text);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _locate() {
    FocusScope.of(context).unfocus();
    _search.clear();
    setState(() => _matches = _index.match(''));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _positions.isAttached && _selected >= 0) {
        _positions.jumpTo(index: _before + _selected);
      }
    });
  }

  Widget _controls(LingferPalette palette) {
    return Row(
      children: [
        Expanded(
          child: CupertinoSearchTextField(
            key: const Key('reader_chapter_search'),
            controller: _search,
            onSuffixTap: () {
              _search.clear();
              setState(() => _matches = _index.match(''));
            },
            placeholder: LingferReaderStrings.findChapter,
            onChanged: (query) =>
                setState(() => _matches = _index.match(query)),
            onSubmitted: (_) => FocusScope.of(context).unfocus(),
            backgroundColor: palette.surface,
            itemColor: palette.inkSecondary,
            padding: const EdgeInsets.symmetric(
              vertical: LingferTokens.space8,
              horizontal: LingferTokens.space4,
            ),
            style: DefaultTextStyle.of(context).style.copyWith(
              color: palette.ink,
              fontSize: LingferTokens.fontSizeBody,
            ),
            placeholderStyle: TextStyle(
              color: palette.inkSecondary,
              fontSize: LingferTokens.fontSizeCaption,
            ),
          ),
        ),
        IconButton(
          key: const Key('reader_locate_chapter'),
          tooltip: LingferReaderStrings.locateChapter,
          onPressed: _selected < 0 ? null : _locate,
          icon: Icon(CupertinoIcons.scope, color: palette.brand),
        ),
      ],
    );
  }

  Widget _item(int raw, LingferPalette palette) {
    if (raw < _before) return widget.shortcuts[raw];
    final i = _matches[raw - _before];
    final chapter = widget.chapters[i];
    final selected = i == _selected;
    final number = _search.text.trim().isNotEmpty
        ? LingferReaderStrings.ordinal(i + 1)
        : null;
    return ListTile(
      key: ValueKey('reader_chapter_$i'),
      contentPadding: EdgeInsets.zero,
      selected: selected,
      subtitle: number == null
          ? null
          : Text(
              number,
              style: TextStyle(
                color: palette.inkSecondary,
                fontSize: LingferTokens.fontSizeCaption,
              ),
            ),
      title: Text(
        chapter.title,
        style: TextStyle(
          color: selected ? palette.brand : palette.ink,
          fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
        ),
      ),
      trailing: selected
          ? Icon(CupertinoIcons.checkmark, color: palette.brand)
          : null,
      onTap: () => widget.onChapter(i),
    );
  }

  Widget _list(LingferPalette palette) {
    final count = _before + _matches.length;
    if (count == 0) {
      return SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: LingferTokens.space16),
        child: Semantics(
          liveRegion: true,
          child: Text(
            _search.text.trim().isEmpty
                ? LingferReaderStrings.noChapters
                : LingferReaderStrings.noMatch,
            style: TextStyle(color: palette.inkSecondary),
          ),
        ),
      );
    }
    if (!_long) {
      return ListView.builder(
        shrinkWrap: true,
        itemCount: count,
        itemBuilder: (_, raw) => _item(raw, palette),
      );
    }
    final start = _before == 0 && _search.text.trim().isEmpty && _selected > 3
        ? _selected - 1
        : 0;
    return ScrollablePositionedList.builder(
      key: ValueKey(_search.text),
      itemScrollController: _positions,
      initialScrollIndex: start,
      itemCount: count,
      itemBuilder: (_, raw) => _item(raw, palette),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    if (!_long) return _list(palette);
    return LayoutBuilder(
      builder: (context, box) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: box.maxHeight),
            child: SingleChildScrollView(
              primary: false,
              padding: const EdgeInsets.only(bottom: LingferTokens.space4),
              child: _controls(palette),
            ),
          ),
          Expanded(child: _list(palette)),
        ],
      ),
    );
  }
}
