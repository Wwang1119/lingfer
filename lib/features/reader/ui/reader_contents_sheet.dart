import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart'
    show Divider, IconButton, ListTile, Material, MaterialType;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/providers.dart';
import '../../../shared/widgets/widgets.dart';
import '../domain/reader_location.dart';
import '../domain/reader_session_controller.dart';
import 'reader_chapter_list.dart';

final readerBookmarksProvider = StreamProvider.autoDispose
    .family<List<ReadingBookmark>, String>(
      (ref, id) => ref.watch(readerDaoProvider).watchBookmarks(id),
    );

class ReaderContentsSheet extends ConsumerStatefulWidget {
  const ReaderContentsSheet({
    required this.window,
    required this.location,
    required this.onChapter,
    required this.onBookmark,
    this.onReturn,
    this.onGuide,
    super.key,
  });
  final ReaderWindowData window;
  final ReaderLocation location;
  final ValueChanged<int> onChapter;
  final ValueChanged<ReadingBookmark> onBookmark;
  final VoidCallback? onReturn;
  final VoidCallback? onGuide;

  @override
  ConsumerState<ReaderContentsSheet> createState() =>
      _ReaderContentsSheetState();
}

class _ReaderContentsSheetState extends ConsumerState<ReaderContentsSheet> {
  bool _bookmarks = false, _working = false;
  String? _notice;
  bool _opening = false;

  void _open(VoidCallback action) {
    if (!mounted || _opening || _working) return;
    _opening = true;
    Navigator.pop(context);
    action();
  }

  Future<void> _change(Future<void> Function() update, String message) async {
    if (_working) return;
    setState(() {
      _working = true;
      _notice = null;
    });
    try {
      await update();
      if (mounted) setState(() => _notice = message);
    } catch (_) {
      if (mounted) setState(() => _notice = LingferReaderStrings.bookmarkFail);
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  String _oldLabel(ReadingBookmark mark) {
    final resume = mark.legacyUnit?.startsWith('resume') ?? false;
    final page = mark.legacyUnit == 'page' || mark.legacyUnit == 'resumePage';
    return LingferReaderStrings.oldLabel(
      resume: resume,
      page: page,
      number: (mark.legacyIndex ?? 0) + 1,
    );
  }

  Future<void> _reanchor(ReadingBookmark mark) async {
    final ok = await showLingferPlatformAlertDialog(
      context: context,
      title: LingferReaderStrings.reanchor,
      message: LingferReaderStrings.moveMark(_oldLabel(mark)),
      confirmLabel: LingferReaderStrings.pinHere,
      cancelLabel: LingferStrings.cancel,
    );
    if (mounted && ok == true) {
      await _change(
        () => ref
            .read(readerDaoProvider)
            .reanchorBookmark(mark, widget.location.bookmark()),
        LingferReaderStrings.moved,
      );
    }
  }

  Future<void> _remove(ReadingBookmark mark) async {
    final ok = await showLingferPlatformAlertDialog(
      context: context,
      title: LingferReaderStrings.removeTitle,
      message: LingferReaderStrings.removeBody,
      confirmLabel: LingferStrings.delete,
      cancelLabel: LingferStrings.cancel,
      isDestructive: true,
    );
    if (mounted && ok == true) {
      await _change(
        () => ref.read(readerDaoProvider).removeBookmark(mark.bookId, mark.id),
        LingferReaderStrings.removed,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final window = widget.window;
    final marks = ref.watch(readerBookmarksProvider(window.book.id));
    final current = widget.location;
    final pinned = marks.asData?.value.any(current.matches) ?? false;
    return LingferBottomSheetShell(
      maxHeightFactor: .80,
      child: Material(
        type: MaterialType.transparency,
        child: LayoutBuilder(
          builder: (context, box) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _tabs(box.maxHeight),
              Flexible(
                child: _bookmarks
                    ? marks.when(
                        loading: () =>
                            const Center(child: CupertinoActivityIndicator()),
                        error: (_, _) => CupertinoButton(
                          onPressed: () => ref.invalidate(
                            readerBookmarksProvider(window.book.id),
                          ),
                          child: const Text(LingferReaderStrings.retryMarks),
                        ),
                        data: (items) => _bookmarkList(items, pinned, palette),
                      )
                    : ReaderChapterList(
                        chapters: window.chapters,
                        currentId: current.paragraph.chapterId,
                        onChapter: (i) => _open(() => widget.onChapter(i)),
                        shortcuts: _shortcuts(palette),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // During keyboard dismissal viewInsets is already zero, but the sheet's
  // animated padding can still leave only a few pixels for the list.
  Widget _tabs(double height) => ConstrainedBox(
    constraints: BoxConstraints(maxHeight: height * .4),
    child: SingleChildScrollView(
      primary: false,
      child: Offstage(
        offstage: !_bookmarks && MediaQuery.viewInsetsOf(context).bottom > 0,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LingferEditorialSegmentedBar<bool>(
              value: _bookmarks,
              items: const [
                EditorialSegmentItem(
                  value: false,
                  label: LingferStrings.tableOfContents,
                ),
                EditorialSegmentItem(
                  value: true,
                  label: LingferReaderStrings.bookmarks,
                ),
              ],
              onChanged: (value) => setState(() {
                _bookmarks = value;
                _notice = null;
              }),
            ),
            const SizedBox(height: LingferTokens.space8),
          ],
        ),
      ),
    ),
  );

  List<Widget> _shortcuts(LingferPalette palette) => [
    if (widget.onReturn != null)
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(CupertinoIcons.arrow_uturn_left, color: palette.brand),
        title: Text(
          LingferReaderStrings.goBack,
          style: TextStyle(color: palette.brand),
        ),
        onTap: () => _open(widget.onReturn!),
      ),
    if (widget.onGuide != null)
      ListTile(
        key: const Key('paper_guide_entry'),
        contentPadding: EdgeInsets.zero,
        leading: Icon(CupertinoIcons.doc_text, color: palette.brand),
        title: Text(
          LingferReaderStrings.guide,
          style: TextStyle(color: palette.brand, fontWeight: FontWeight.w600),
        ),
        subtitle: const Text(LingferReaderStrings.guideDetail),
        trailing: const Icon(CupertinoIcons.chevron_right, size: 16),
        onTap: () => _open(widget.onGuide!),
      ),
  ];

  Widget _bookmarkList(
    List<ReadingBookmark> items,
    bool pinned,
    LingferPalette palette,
  ) => ListView.builder(
    shrinkWrap: true,
    itemCount: items.length + 1,
    itemBuilder: (context, index) {
      if (index == 0) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CupertinoButton(
              key: const Key('reader_add_bookmark'),
              padding: EdgeInsets.zero,
              onPressed: pinned || _working
                  ? null
                  : () => _change(
                      () => ref
                          .read(readerDaoProvider)
                          .insertBookmark(
                            widget.location.bookmark().toCompanion(false),
                          ),
                      LingferReaderStrings.added,
                    ),
              child: Text(
                pinned
                    ? LingferReaderStrings.pinned
                    : LingferReaderStrings.addHere,
                style: TextStyle(
                  color: pinned ? palette.inkSecondary : palette.brand,
                ),
              ),
            ),
            if (_notice != null)
              Semantics(
                liveRegion: true,
                child: Text(
                  _notice!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: palette.inkSecondary),
                ),
              ),
            Divider(color: palette.divider),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: LingferTokens.space24,
                ),
                child: Text(
                  LingferReaderStrings.emptyMarks,
                  style: TextStyle(color: palette.inkSecondary),
                ),
              ),
          ],
        );
      }
      final mark = items[index - 1];
      final unresolved = mark.paragraphId == null && mark.pdfPage == null;
      final page = mark.pdfPage;
      final date = mark.createdAt;
      final line = [
        if (mark.legacyUnit != null) _oldLabel(mark),
        if (page != null) LingferReaderStrings.originalPage(page + 1),
        if (date.millisecondsSinceEpoch > 0)
          '${date.year}.${date.month}.${date.day}',
      ].join(' · ');
      return ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(
          unresolved
              ? LingferReaderStrings.unresolved
              : (mark.excerpt.isEmpty
                    ? LingferReaderStrings.pdfBookmark
                    : mark.excerpt),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: palette.ink),
        ),
        subtitle: Text(
          unresolved ? LingferReaderStrings.reanchorHere(line) : line,
          style: TextStyle(color: palette.inkSecondary),
        ),
        trailing: IconButton(
          tooltip: LingferReaderStrings.deleteBookmark,
          icon: Icon(
            CupertinoIcons.trash,
            size: 19,
            color: palette.inkSecondary,
          ),
          onPressed: _working ? null : () => _remove(mark),
        ),
        onTap: _working
            ? null
            : () => unresolved
                  ? _reanchor(mark)
                  : _open(() => widget.onBookmark(mark)),
      );
    },
  );
}
