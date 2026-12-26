part of 'learning_sheet.dart';

String _shortTime(DateTime time) {
  final t = time.toLocal();
  String two(int i) => i.toString().padLeft(2, '0');
  return '${t.month} 月 ${t.day} 日 ${two(t.hour)}:${two(t.minute)}';
}

String _status(LearningController control) {
  final data = control.summary;
  if (control.busy) return '正在处理，请稍候';
  if (control.issue != null && control.issue!.code != 'erased') return '需要处理';
  if (data == null) return '仅在本机';
  if (!control.active) return '同步已暂停';
  if (data.conflicts > 0 || data.skipped > 0) return '需要处理';
  if (data.pending > 0) return '${data.pending} 条待同步';
  if (data.positions > 0) return '有 ${data.positions} 处阅读位置可接续';
  return data.lastSuccess == null
      ? '等待同步'
      : '已同步 · ${_shortTime(data.lastSuccess!)}';
}

class SettingsLearningCard extends ConsumerWidget {
  const SettingsLearningCard({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final control = ref.watch(learningControllerProvider);
    if (control == null) return const SizedBox.shrink();
    final palette = LingferAppTheme.paletteOf(context);
    return ListenableBuilder(
      listenable: control,
      builder: (context, child) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Semantics(
          button: true,
          child: LingferSurfaceCard(
            key: const Key('learning_sync_card'),
            onTap: () => LearningSheet.show(context, control: control),
            child: Row(
              children: [
                Icon(
                  control.active
                      ? CupertinoIcons.cloud
                      : CupertinoIcons.device_phone_portrait,
                  color: palette.brand,
                  size: 24,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '学习同步',
                        style: TextStyle(
                          color: palette.ink,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _status(control),
                        style: TextStyle(
                          color: palette.inkSecondary,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (control.busy)
                  const CupertinoActivityIndicator()
                else
                  Icon(
                    CupertinoIcons.chevron_right,
                    color: palette.inkSecondary,
                    size: 16,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LearningOverview extends StatelessWidget {
  const _LearningOverview({
    required this.control,
    required this.working,
    required this.onInspect,
    required this.onErase,
    required this.onExport,
    required this.onConflicts,
    required this.onPause,
    required this.onSync,
  });

  final LearningController control;
  final bool working;
  final VoidCallback onInspect, onErase, onExport, onConflicts, onSync;
  final VoidCallback? onPause;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: _overview(
      context,
      control,
      LingferAppTheme.paletteOf(context),
      working,
    ),
  );

  List<Widget> _overview(
    BuildContext context,
    LearningController ctrl,
    LingferPalette colors,
    bool working,
  ) {
    final summary = ctrl.summary;
    final log = ctrl.journal;
    final issue = ctrl.issue;
    final info = TextStyle(
      fontSize: 14,
      height: 1.55,
      color: colors.inkSecondary,
    );
    final active = ctrl.active;
    final pending = (summary?.pending ?? 0);
    return [
      LingferSurfaceCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _status(ctrl),
              style: TextStyle(
                color: colors.brand,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            if (log == null)
              Text('目前使用游客书架。确认开启后会为这个账号建立独立书架，你可以选择是否复制本机资料。', style: info)
            else ...[
              Text('当前使用账号书架。退出后回到游客书架，未上传的修改留在本机账号内。', style: info),
              if (active && summary != null)
                Text(
                  [
                    '生词和复习',
                    if (summary.options.examples) '例句和句中义',
                    if (summary.options.positions) '阅读位置',
                  ].join(' · '),
                  style: info,
                ),
              if (summary?.lastSuccess != null)
                Text(
                  '上次完整同步  ${_shortTime(summary!.lastSuccess!)}',
                  style: info,
                ),
              if (pending > 0) Text('还有 $pending 条修改待处理', style: info),
              if ((summary?.held ?? 0) > 0)
                Text('${summary!.held} 条在已关闭范围内，暂留本机。', style: info),
              if ((summary?.skipped ?? 0) > 0)
                Text(
                  '${summary!.skipped} 项缺少可用锚点或超出格式限制，已保留在本机。可编辑或导出检查。',
                  style: info,
                ),
            ],
            if (issue != null) ...[
              const SizedBox(height: 8),
              Text(
                issue.message,
                style: info.copyWith(
                  color: issue.code == 'erased' ? colors.brand : colors.danger,
                ),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 14),
      if ((summary?.conflicts ?? 0) + (summary?.positions ?? 0) > 0) ...[
        LingferPrimaryButton(
          label: '查看需要处理的记录',
          onPressed: working ? null : onConflicts,
        ),
        const SizedBox(height: 10),
      ],
      if (active && ctrl.canRetry) ...[
        LingferPrimaryButton(
          label: issue == null ? '立即同步' : '重试同步',
          onPressed: working ? null : onSync,
        ),
        const SizedBox(height: 10),
      ],
      if (active)
        LingferSecondaryButton(
          label: '调整同步内容',
          onPressed: working ? null : onInspect,
        )
      else
        LingferPrimaryButton(
          key: const Key('learning_choose'),
          label: log == null ? '开启学习同步' : '重新选择同步内容',
          onPressed: working ? null : onInspect,
        ),
      if (log == null) ...[
        const SizedBox(height: 10),
        LingferSecondaryButton(
          label: '暂时不用',
          onPressed: working ? null : () => Navigator.of(context).pop(),
        ),
      ],
      if (active || ctrl.canRetryPause) ...[
        const SizedBox(height: 10),
        LingferSecondaryButton(
          label: active ? '暂停本机同步' : '重试撤销授权',
          onPressed: onPause,
        ),
      ],
      if (log != null) ...[
        const SizedBox(height: 10),
        LingferSecondaryButton(
          label: '导出本机学习记录',
          icon: CupertinoIcons.square_arrow_up,
          onPressed: working ? null : onExport,
        ),
      ],
      const SizedBox(height: 14),
      Text('同步和在线释义可分别关闭。不会上传书籍文件、扫描图片、文件路径、完整查词历史或 AI 缓存。', style: info),
      const SizedBox(height: 10),
      if (log != null || issue?.code != 'erased')
        CupertinoButton(
          minimumSize: const Size.square(LingferTokens.minTouchTarget),
          onPressed: working ? null : onErase,
          child: Text('删除云端副本', style: TextStyle(color: colors.danger)),
        ),
    ];
  }
}
