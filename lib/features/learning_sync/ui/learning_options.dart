part of 'learning_sheet.dart';

/// A preview owns its choices. Reopening, changing accounts or going back
/// discards unconfirmed switches without touching the current grant.
class _LearningOptions extends StatefulWidget {
  const _LearningOptions({
    required this.preview,
    required this.working,
    required this.initial,
    required this.onBack,
    required this.onEnable,
    super.key,
  });
  final SyncPreview preview;
  final SyncOptions initial;
  final bool working;
  final VoidCallback onBack;
  final void Function(SyncOptions, bool) onEnable;
  @override
  State<_LearningOptions> createState() => _LearningOptionsState();
}

class _LearningOptionsState extends State<_LearningOptions> {
  bool _copy = false;
  late bool _examples = widget.initial.examples;
  late bool _positions = widget.initial.positions;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: _options(
      widget.preview,
      LingferAppTheme.paletteOf(context),
      widget.working,
    ),
  );

  List<Widget> _options(
    SyncPreview preview,
    LingferPalette colors,
    bool working,
  ) {
    final counts = preview.counts;
    final include = !preview.newProfile || _copy;
    final info = TextStyle(
      fontSize: 14,
      height: 1.5,
      color: colors.inkSecondary,
    );
    Widget option(
      String key,
      String title,
      String description,
      bool selected,
      ValueChanged<bool> toggle,
    ) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: colors.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Switch.adaptive(
                  key: Key(key),
                  value: selected,
                  activeTrackColor: colors.brand,
                  onChanged: working ? null : (v) => setState(() => toggle(v)),
                ),
              ],
            ),
            Text(description, style: info),
          ],
        ),
      ),
    );
    return [
      if (preview.reset) ...[
        Text(
          '云端副本已变更。重新合并会再次上传本机所选内容。',
          style: info.copyWith(color: colors.danger),
        ),
        const SizedBox(height: 12),
      ],
      LingferSurfaceCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              preview.newProfile ? '游客书架' : '本机账号书架',
              style: TextStyle(fontWeight: FontWeight.w600, color: colors.ink),
            ),
            const SizedBox(height: 6),
            Text(
              '${counts.words} 个词 · ${counts.reviews} 个已复习词\n${counts.examples} 条例句 · ${counts.positions} 处阅读进度',
              style: info,
            ),
            if (preview.newProfile) ...[
              Divider(color: colors.divider, height: 22),
              option(
                'learning_copy',
                '复制本机资料',
                '默认使用空白账号书架。开启后会复制${counts.books > 0 ? '${counts.books} 本书、批注和' : ''}学习记录，占用额外空间。游客资料不变。',
                _copy,
                (v) => _copy = v,
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 16),
      Text(
        '生词和复习',
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: colors.ink,
        ),
      ),
      const SizedBox(height: 4),
      Text('只合并已收藏或标为认识的词，包括词形、掌握状态、复习计划、近期查词日期和首次忘记次数。', style: info),
      const SizedBox(height: 6),
      option(
        'learning_examples',
        '例句和句中义',
        '原句和释义可能包含私人信息。开启后也会发送出处的文件指纹和段落号。关闭时仍可用本机词典复习。',
        _examples,
        (v) => _examples = v,
      ),
      Divider(color: colors.divider, height: 10),
      option(
        'learning_positions',
        '阅读位置',
        '只发送文件指纹和定位信息。在其他设备上仍需准备同一版原书。',
        _positions,
        (v) => _positions = v,
      ),
      const SizedBox(height: 12),
      Text(
        include
            ? '本次涉及 ${counts.words} 个词和 ${counts.reviews} 份复习进度${_examples ? '、${counts.examples} 条例句' : ''}${_positions ? '、${counts.positions} 处位置' : ''}。'
            : '游客资料不会上传。已有的云端记录会按选择下载到账号书架。',
        style: info,
      ),
      const SizedBox(height: 8),
      Text('确认后会在前台自动同步。关闭单项可停止后续传输，已经同步的云端内容仍会保留。', style: info),
      const SizedBox(height: 16),
      LingferPrimaryButton(
        key: const Key('learning_confirm'),
        label: preview.reset ? '确认重新合并' : '确认开启同步',
        onPressed: working
            ? null
            : () => widget.onEnable(
                SyncOptions(examples: _examples, positions: _positions),
                _copy,
              ),
      ),
      const SizedBox(height: 10),
      LingferSecondaryButton(
        label: '返回',
        onPressed: working ? null : widget.onBack,
      ),
    ];
  }
}
