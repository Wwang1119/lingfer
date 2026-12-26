part of 'learning_sheet.dart';

class SyncConflicts extends StatefulWidget {
  const SyncConflicts({
    super.key,
    required this.control,
    required this.onBack,
    this.toTop,
  });
  final VoidCallback? toTop;
  final LearningController control;
  final VoidCallback onBack;
  @override
  State<SyncConflicts> createState() => _SyncConflictsState();
}

class _SyncConflictsState extends State<SyncConflicts> {
  late Future<_Group> _items;
  final _starts = <ConflictCursor?>[null];
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _items = _loadGroup(widget.control.journal!, null);
  }

  bool get _current =>
      mounted &&
      ModalRoute.of(context)?.isCurrent == true &&
      widget.control.isCurrent();

  void _reload({ConflictCursor? after, bool previous = false}) {
    if (!_current || _busy) return;
    if (previous && _starts.length > 1) _starts.removeLast();
    if (after != null) _starts.add(after);
    setState(() {
      _error = null;
      _items = _loadGroup(widget.control.journal!, _starts.last);
    });
    widget.toTop?.call();
  }

  Future<void> _resolve(_Decision item, bool keep) async {
    if (_busy || widget.control.busy || !_current) return;
    final control = widget.control;
    setState(() {
      _busy = true;
      _error = null;
    });
    var refresh = false;
    try {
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

      if (ok != true || !_current || !identical(control, widget.control)) {
        return;
      }
      refresh = true;
      await control.resolve(c, keepLocal: keep);
    } on SyncFailure catch (e) {
      _error = e.message;
    } catch (_) {
      _error = '操作未完成，原记录仍保留。请重试。';
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          if (refresh) {
            _items = _loadGroup(widget.control.journal!, _starts.last);
          }
        });
        if (refresh) widget.toTop?.call();
      }
    }
  }

  Widget _card(_Decision item, LingferPalette palette) {
    final conflict = item.conflict;
    final disabled = _busy || widget.control.busy;
    final position =
        conflict.kind == 'position' && conflict.remote?.payload != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: LingferSurfaceCard(
        key: ValueKey(conflict.key),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                item.title,
                style: TextStyle(
                  color: palette.ink,
                  fontWeight: FontWeight.w600,
                  fontSize: 17,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              item.detail,
              style: TextStyle(color: palette.inkSecondary, height: 1.5),
            ),
            if (item.matched) ...[
              const SizedBox(height: 12),
              LingferPrimaryButton(
                label: position
                    ? '从另一台设备的位置继续'
                    : conflict.review
                    ? '采用已确认的复习计划'
                    : '采用云端',
                onPressed: disabled ? null : () => _resolve(item, false),
              ),
              if (item.canKeep) ...[
                const SizedBox(height: 8),
                LingferSecondaryButton(
                  label: position ? '继续本机位置' : '保留本机',
                  onPressed: disabled ? null : () => _resolve(item, true),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _page(AsyncSnapshot<_Group> snapshot, LingferPalette palette) {
    if (snapshot.connectionState != ConnectionState.done) {
      return const Center(child: CupertinoActivityIndicator());
    }
    final batch = snapshot.data;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_starts.length > 1 || batch?.next != null) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              '第 ${_starts.length} 组',
              style: TextStyle(color: palette.inkSecondary),
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (_starts.length > 1) ...[
          LingferSecondaryButton(
            label: '上一组',
            onPressed: _busy ? null : () => _reload(previous: true),
          ),
          const SizedBox(height: 12),
        ],
        if (batch == null) ...[
          Text('这组记录读取失败，请重试。', style: TextStyle(color: palette.danger)),
          const SizedBox(height: 10),
          LingferSecondaryButton(
            label: '重新读取',
            onPressed: _busy ? null : _reload,
          ),
        ] else if (batch.items.isEmpty)
          Text(
            _starts.length == 1 ? '当前没有需要处理的记录。' : '这组记录已处理。',
            style: TextStyle(color: palette.ink),
          )
        else ...[
          for (final item in batch.items) _card(item, palette),
          if (batch.next != null)
            LingferSecondaryButton(
              label: '下一组',
              onPressed: _busy ? null : () => _reload(after: batch.next),
            ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null)
          Semantics(
            liveRegion: true,
            child: Text(_error!, style: TextStyle(color: palette.danger)),
          ),
        FutureBuilder<_Group>(
          future: _items,
          builder: (_, snapshot) => _page(snapshot, palette),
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
