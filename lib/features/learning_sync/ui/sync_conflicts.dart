part of 'learning_sheet.dart';

typedef _Decision = ({
  LearningConflict conflict,
  String title,
  String detail,
  bool matched,
});

class SyncConflicts extends StatefulWidget {
  const SyncConflicts({super.key, required this.control, required this.onBack});
  final LearningController control;
  final VoidCallback onBack;
  @override
  State<SyncConflicts> createState() => _SyncConflictsState();
}

class _SyncConflictsState extends State<SyncConflicts> {
  late Future<List<_Decision>> _items;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _items = _load();
  }

  Future<List<_Decision>> _load() async {
    final journal = widget.control.journal!;
    final conflicts = await journal.conflicts(limit: 12);
    final result = <_Decision>[];
    for (final c in conflicts) {
      final remote = c.remote;
      final payload = remote?.payload;
      final position = c.kind == 'position';
      final match = position && remote != null && payload != null
          ? await journal.matchPosition(remote)
          : null;
      final name = c.key.split('@').first.replaceFirst('en:', '');
      final title = position
          ? match?.book.title ??
                '需要原书 · ${c.key.split(':').last.substring(0, 8)}'
          : name;
      final String detail;
      if (payload == null) {
        final sentence = await journal.localExample(c);
        detail = c.kind == 'example' && remote == null
            ? '云端未找到关联词条。请先处理对应词条，再检查例句。'
            : sentence == null
            ? '另一台设备已删除这条记录。'
            : '另一台设备已删除这条例句。\n本机原句\n$sentence';
      } else if (c.removesCard) {
        detail = '云端仅保留“认识”标记。采用云端会移除本机词卡、例句和复习计划。';
      } else if (position) {
        final page = payload['page'] as int?;
        final text = page == null
            ? '第 ${(payload['section'] as int) + 1} 章，第 ${(payload['paragraph'] as int) + 1} 段'
            : '第 ${page + 1} 页，页内 ${((payload['fraction'] as num) * 100).round()}%';
        detail =
            '上次在另一台设备读到$text。${match == null ? '请先从书架导入同一版文件。版本或段落不同会保留本机位置。' : '回读前文也会被保留，请选择要继续的位置。'}';
      } else if (c.kind == 'example') {
        final sense = payload['sense'] as String;
        detail =
            '云端原句\n${payload['sentence']}${sense.isEmpty ? '' : '\n句中义  $sense'}';
      } else if (c.review) {
        final review = payload['review'] as SyncMap?;
        final due = review?['due'] as int?;
        detail =
            '复习计划已在其他设备上更新。${due == null ? '' : '下次为 ${_shortTime(DateTime.fromMillisecondsSinceEpoch(due * 1000))}。'}同一轮只计一次。';
      } else {
        final state = switch (payload['state']) {
          'known' => '认识',
          'mastered' => '已掌握',
          _ => '学习中',
        };
        detail = '另一台设备将此词标为“$state”。';
      }
      result.add((
        conflict: c,
        title: title,
        detail: detail,
        matched: !position || match != null || payload == null,
      ));
    }
    return result;
  }

  Future<void> _resolve(_Decision item, bool keep) async {
    if (_busy) return;
    final c = item.conflict;
    final deleting = (c.remote?.payload == null || c.removesCard) && !keep;
    final choice = keep ? '保留本机' : '采用云端';
    final ok = await showLingferPlatformAlertDialog(
      context: context,
      title: '$choice？',
      message: deleting
          ? c.kind == 'example'
                ? '本机这条例句也会移除。原书和其他例句会保留。'
                : c.removesCard && c.remote?.payload != null
                ? '本机仅保留“认识”标记。将移除词卡、例句和复习计划。'
                : '本机对应记录和它的例句也将移除。请先导出需要保留的资料。'
          : keep
          ? '本机当前状态将作为新的合并结果。'
          : c.pending > 0
          ? '这会替换本机 ${c.pending} 条待处理修改。需要保留的记录请先导出。'
          : '将在本机使用这条云端记录。',
      confirmLabel: choice,
      cancelLabel: '取消',
      isDestructive: deleting,
    );
    if (ok != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.control.resolve(c, keepLocal: keep);
    } on SyncFailure catch (e) {
      _error = e.message;
    } catch (_) {
      _error = '操作未完成，原记录仍保留。请重试。';
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _items = _load();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null)
          Text(_error!, style: TextStyle(color: palette.danger)),
        FutureBuilder<List<_Decision>>(
          future: _items,
          builder: (context, snapshot) {
            if (snapshot.hasError) return const Text('读取失败，请返回重试。');
            final items = snapshot.data;
            if (items == null) {
              return const Center(child: CupertinoActivityIndicator());
            }
            if (items.isEmpty) {
              return Text('当前没有需要处理的记录。', style: TextStyle(color: palette.ink));
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final item in items) ...[
                  LingferSurfaceCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          item.title,
                          style: TextStyle(
                            color: palette.ink,
                            fontWeight: FontWeight.w600,
                            fontSize: 17,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          item.detail,
                          style: TextStyle(
                            color: palette.inkSecondary,
                            height: 1.5,
                          ),
                        ),
                        if (item.matched) ...[
                          const SizedBox(height: 12),
                          LingferPrimaryButton(
                            label: item.conflict.kind == 'position'
                                ? '从另一台设备的位置继续'
                                : item.conflict.review
                                ? '采用已确认的复习计划'
                                : '采用云端',
                            onPressed: _busy || widget.control.busy
                                ? null
                                : () => _resolve(item, false),
                          ),
                          if (!item.conflict.review &&
                              item.conflict.remote != null) ...[
                            const SizedBox(height: 8),
                            LingferSecondaryButton(
                              label: item.conflict.kind == 'position'
                                  ? '继续本机位置'
                                  : '保留本机',
                              onPressed: _busy || widget.control.busy
                                  ? null
                                  : () => _resolve(item, true),
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: 14),
        LingferSecondaryButton(
          label: '返回同步设置',
          onPressed: _busy ? null : widget.onBack,
        ),
      ],
    );
  }
}
