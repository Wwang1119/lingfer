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

  void _open(VoidCallback action) {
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
      if (mounted) setState(() => _notice = '无法保存更改，请检查存储空间后重试。');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  String _oldLabel(ReadingBookmark mark) {
    final resume = mark.legacyUnit?.startsWith('resume') ?? false;
    final page = mark.legacyUnit == 'page' || mark.legacyUnit == 'resumePage';
    return '${resume ? '旧版进度 · ' : ''}旧版第 ${(mark.legacyIndex ?? 0) + 1} ${page ? '页' : '段'}';
  }

  Future<void> _reanchor(ReadingBookmark mark) async {
    final ok = await showLingferPlatformAlertDialog(
      context: context,
      title: '为旧书签重新定位',
      message: '${_oldLabel(mark)}只记录了旧排版中的位置。确认将书签移到当前阅读位置？原编号会保留。',
      confirmLabel: '定位到这里',
      cancelLabel: '取消',
    );
    if (mounted && ok == true) {
      await _change(
        () => ref
            .read(readerDaoProvider)
            .reanchorBookmark(mark, widget.location.bookmark()),
        '书签已重新定位',
      );
    }
  }

  Future<void> _remove(ReadingBookmark mark) async {
    final ok = await showLingferPlatformAlertDialog(
      context: context,
      title: '删除这条书签？',
      message: '原文、高亮和生词都会保留。',
      confirmLabel: '删除',
      cancelLabel: '取消',
      isDestructive: true,
    );
    if (mounted && ok == true) {
      await _change(
        () => ref.read(readerDaoProvider).removeBookmark(mark.bookId, mark.id),
        '书签已删除',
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
    final beforeList =
        (widget.onReturn == null ? 0 : 1) + (widget.onGuide == null ? 0 : 1);
    return LingferBottomSheetShell(
      maxHeightFactor: .80,
      child: Material(
        type: MaterialType.transparency,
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
                EditorialSegmentItem(value: true, label: '书签'),
              ],
              onChanged: (value) => setState(() {
                _bookmarks = value;
                _notice = null;
              }),
            ),
            const SizedBox(height: LingferTokens.space8),
            Flexible(
              child: _bookmarks
                  ? marks.when(
                      loading: () =>
                          const Center(child: CupertinoActivityIndicator()),
                      error: (_, _) => CupertinoButton(
                        onPressed: () => ref.invalidate(
                          readerBookmarksProvider(window.book.id),
                        ),
                        child: const Text('重新读取书签'),
                      ),
                      data: (items) => _bookmarkList(items, pinned, palette),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      itemCount: window.chapters.length + beforeList,
                      itemBuilder: (context, raw) {
                        if (raw == 0 && widget.onReturn != null) {
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              CupertinoIcons.arrow_uturn_left,
                              color: palette.brand,
                            ),
                            title: Text(
                              '回到跳转前的位置',
                              style: TextStyle(color: palette.brand),
                            ),
                            onTap: () => _open(widget.onReturn!),
                          );
                        }
                        if (raw < beforeList) {
                          return ListTile(
                            key: const Key('paper_guide_entry'),
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              CupertinoIcons.doc_text,
                              color: palette.brand,
                            ),
                            title: Text(
                              '论文导读',
                              style: TextStyle(
                                color: palette.brand,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: const Text('在本机查看章节、原文线索和图表'),
                            trailing: const Icon(
                              CupertinoIcons.chevron_right,
                              size: 16,
                            ),
                            onTap: () => _open(widget.onGuide!),
                          );
                        }
                        final i = raw - beforeList;
                        final chapter = window.chapters[i];
                        final selected =
                            current.paragraph.chapterId == chapter.id;
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          selected: selected,
                          title: Text(
                            chapter.title,
                            style: TextStyle(
                              color: selected ? palette.brand : palette.ink,
                              fontWeight: selected
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                            ),
                          ),
                          trailing: selected
                              ? Icon(
                                  CupertinoIcons.checkmark,
                                  color: palette.brand,
                                )
                              : null,
                          onTap: () => _open(() => widget.onChapter(i)),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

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
                      '已添加书签',
                    ),
              child: Text(
                pinned ? '当前位置已有书签' : '在这里添加书签',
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
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  '还没有书签。读到想回看的地方，就在这里标记。',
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
        if (page != null) '原版第 ${page + 1} 页',
        if (date.millisecondsSinceEpoch > 0)
          '${date.year}.${date.month}.${date.day}',
      ].join(' · ');
      return ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(
          unresolved
              ? '旧排版位置待确认'
              : (mark.excerpt.isEmpty ? '原版 PDF 书签' : mark.excerpt),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: palette.ink),
        ),
        subtitle: Text(
          unresolved ? '$line · 点此重新定位' : line,
          style: TextStyle(color: palette.inkSecondary),
        ),
        trailing: IconButton(
          tooltip: '删除书签',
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
