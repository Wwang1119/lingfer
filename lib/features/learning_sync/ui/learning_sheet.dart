import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/learning_journal.dart';
import '../domain/learning_controller.dart';
import '../domain/sync_models.dart';

part 'sync_conflicts.dart';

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
            onTap: () => LearningSheet.show(context),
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

class LearningSheet extends ConsumerStatefulWidget {
  const LearningSheet({super.key});
  static Future<void> show(BuildContext context) =>
      LingferBottomSheetShell.show<void>(
        context: context,
        builder: (_) => const LearningSheet(),
      );
  @override
  ConsumerState<LearningSheet> createState() => _LearningSheetState();
}

class _LearningSheetState extends ConsumerState<LearningSheet> {
  SyncPreview? _preview;
  bool _copy = false;
  bool _examples = false;
  bool _positions = false;
  bool _working = false;
  bool _showConflicts = false;
  String? _error;
  String? _notice;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _action(Future<void> Function() work) async {
    if (_working) return;
    setState(() {
      _working = true;
      _notice = null;
      _error = null;
    });
    try {
      await work();
    } on SyncFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = '本次操作未完成。请检查网络和本机空间后重试。');
    } finally {
      if (mounted) {
        setState(() => _working = false);
        if (_scroll.hasClients) _scroll.jumpTo(0);
      }
    }
  }

  Future<void> _inspect(LearningController ctrl) => _action(() async {
    final result = await ctrl.preview();
    if (!mounted) return;
    setState(() {
      _preview = result;
      _copy = false;
      _examples = ctrl.active && ctrl.summary?.options.examples == true;
      _positions = ctrl.active && ctrl.summary?.options.positions == true;
    });
  });

  Future<bool> _confirm(
    String title,
    String text,
    String confirm, {
    bool destructive = false,
  }) async =>
      await showLingferPlatformAlertDialog(
        context: context,
        title: title,
        message: text,
        confirmLabel: confirm,
        cancelLabel: '取消',
        isDestructive: destructive,
      ) ==
      true;

  Future<void> _enable(LearningController ctrl, SyncPreview preview) =>
      _action(() async {
        if (preview.reset &&
            !await _confirm(
              '重新合并这台设备的记录？',
              '旧云端副本已被删除或重置。重新合并会把当前选中的本机资料再次上传，并替换旧的待发送操作。建议先导出记录。',
              '重新合并',
            )) {
          return;
        }
        if (!mounted) return;
        await ctrl.enable(
          preview,
          SyncOptions(examples: _examples, positions: _positions),
          copyGuest: _copy,
          confirmReset: preview.reset,
        );
        if (!mounted) return;
        setState(() => _preview = null);
      });

  Future<void> _erase(LearningController ctrl) => _action(() async {
    final info = await ctrl.preview();
    if (!mounted) return;
    if (info.generation == null) {
      setState(() => _notice = '当前账号没有云端学习副本。');
      return;
    }
    if (!await _confirm(
      '删除全部云端学习记录？',
      '所有设备的云端生词、复习进度、已选原句和位置都将清除。设备上的书籍和学习记录保留。继续同步需要重新授权。此操作无法撤回。',
      '删除云端副本',
      destructive: true,
    )) {
      return;
    }
    if (!mounted) return;
    await ctrl.erase(info.generation!);
    if (mounted) setState(() => _preview = null);
  });

  Future<void> _export(LearningJournal journal) => _action(() async {
    if (!await _confirm(
      '保存本机学习记录？',
      'JSON 文件包含本账号的词条、复习计划、原句、阅读位置摘要和待处理的修改，包括未授权上传的例句。文件不加密，请选择自己信任的位置。',
      '选择保存位置',
    )) {
      return;
    }
    final data = await journal.exportRecords();
    if (!mounted) return;
    final path = await FilePicker.platform.saveFile(
      dialogTitle: '保存学习记录',
      fileName:
          'lingfer-learning-${DateTime.now().millisecondsSinceEpoch}.json',
      bytes: utf8.encode(data),
    );
    if (mounted && path != null) setState(() => _notice = '已导出本机学习记录。');
  });

  @override
  Widget build(BuildContext context) {
    final ctrl = ref.watch(learningControllerProvider);
    if (ctrl == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, child) {
        final colors = LingferAppTheme.paletteOf(context);
        final preview = _preview;
        final working = ctrl.busy || _working;
        return LingferBottomSheetShell(
          title: _showConflicts
              ? '处理同步记录'
              : preview == null
              ? '学习同步'
              : '选择同步内容',
          maxHeightFactor: .93,
          trailing: working ? const CupertinoActivityIndicator() : null,
          child: SingleChildScrollView(
            controller: _scroll,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_error != null || _notice != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        _error ?? _notice!,
                        style: TextStyle(
                          color: _error == null ? colors.brand : colors.danger,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ),
                if (_showConflicts && ctrl.journal != null)
                  SyncConflicts(
                    control: ctrl,
                    onBack: () => setState(() => _showConflicts = false),
                  )
                else if (preview == null)
                  ..._overview(ctrl, colors, working)
                else
                  ..._options(ctrl, preview, colors, working),
              ],
            ),
          ),
        );
      },
    );
  }

  List<Widget> _overview(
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
          onPressed: working
              ? null
              : () => setState(() => _showConflicts = true),
        ),
        const SizedBox(height: 10),
      ],
      if (active && ctrl.canRetry) ...[
        LingferPrimaryButton(
          label: issue == null ? '立即同步' : '重试同步',
          onPressed: working ? null : ctrl.sync,
        ),
        const SizedBox(height: 10),
      ],
      if (active)
        LingferSecondaryButton(
          label: '调整同步内容',
          onPressed: working ? null : () => _inspect(ctrl),
        )
      else
        LingferPrimaryButton(
          key: const Key('learning_choose'),
          label: log == null ? '开启学习同步' : '重新选择同步内容',
          onPressed: working ? null : () => _inspect(ctrl),
        ),
      if (log == null) ...[
        const SizedBox(height: 10),
        LingferSecondaryButton(
          label: '暂时不用',
          onPressed: working ? null : () => Navigator.of(context).pop(),
        ),
      ],
      if (log != null) ...[
        if (active || issue?.code == 'revocation_pending') ...[
          const SizedBox(height: 10),
          LingferSecondaryButton(
            label: active ? '暂停本机同步' : '重试撤销授权',
            onPressed: _working ? null : ctrl.pause,
          ),
        ],
        const SizedBox(height: 10),
        LingferSecondaryButton(
          label: '导出本机学习记录',
          icon: CupertinoIcons.square_arrow_up,
          onPressed: working ? null : () => _export(log),
        ),
      ],
      const SizedBox(height: 14),
      Text('同步和在线释义可分别关闭。不会上传书籍文件、扫描图片、文件路径、完整查词历史或 AI 缓存。', style: info),
      const SizedBox(height: 10),
      if (log != null || issue?.code != 'erased')
        CupertinoButton(
          onPressed: working ? null : () => _erase(ctrl),
          child: Text('删除云端副本', style: TextStyle(color: colors.danger)),
        ),
    ];
  }

  List<Widget> _options(
    LearningController ctrl,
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
        '原句和释义可能含有私人文字。开启后也会发送出处的文件指纹和段落号。关闭时仍可用本机词典复习。',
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
        onPressed: working ? null : () => _enable(ctrl, preview),
      ),
      const SizedBox(height: 10),
      LingferSecondaryButton(
        label: '返回',
        onPressed: working ? null : () => setState(() => _preview = null),
      ),
    ];
  }
}
