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

part 'conflict_page.dart';
part 'learning_options.dart';
part 'learning_overview.dart';
part 'sync_conflicts.dart';

class LearningSheet extends ConsumerStatefulWidget {
  const LearningSheet({this.openedAs, super.key});
  final LearningController? openedAs;

  static Future<void> show(
    BuildContext context, {
    LearningController? control,
  }) async {
    final current = ProviderScope.containerOf(
      context,
      listen: false,
    ).read(learningControllerProvider);
    if (current == null || control != null && !identical(control, current)) {
      return;
    }
    await LingferBottomSheetShell.show<void>(
      context: context,
      builder: (_) => LearningSheet(openedAs: current),
    );
  }

  @override
  ConsumerState<LearningSheet> createState() => _LearningSheetState();
}

class _LearningSheetState extends ConsumerState<LearningSheet> {
  late final LearningController? _openedAs;
  SyncPreview? _preview;
  bool _working = false;
  bool _showConflicts = false;
  String? _error;
  String? _notice;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _openedAs = widget.openedAs ?? ref.read(learningControllerProvider);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  bool get _sameSession =>
      mounted &&
      _openedAs != null &&
      identical(ref.read(learningControllerProvider), _openedAs);
  bool get _current =>
      _sameSession && ModalRoute.of(context)?.isCurrent == true;

  Widget _stale() {
    if (ModalRoute.isCurrentOf(context) == true) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            !_sameSession &&
            ModalRoute.of(context)?.isCurrent == true) {
          Navigator.of(context).maybePop();
        }
      });
    }
    return const LingferBottomSheetShell(child: Text('学习档案已切换，请重新打开同步设置。'));
  }

  void _toTop() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _navigate({bool conflicts = false}) {
    if (!_current || _working) return;
    setState(() {
      _preview = null;
      _error = null;
      _notice = null;
      _showConflicts = conflicts;
    });
    _toTop();
  }

  Future<void> _action(Future<void> Function() work) async {
    if (_working || !_current) return;
    setState(() {
      _working = true;
      _notice = null;
      _error = null;
    });
    try {
      await work();
    } on SyncFailure catch (e) {
      if (_sameSession) _error = e.message;
    } catch (_) {
      if (_sameSession) _error = '本次操作未完成。请检查网络和本机空间后重试。';
    } finally {
      if (_sameSession) {
        setState(() => _working = false);
        _toTop();
      }
    }
  }

  Future<void> _inspect(LearningController ctrl) => _action(() async {
    final result = await ctrl.preview();
    if (_current) _preview = result;
  });

  Future<bool> _confirm(
    String title,
    String text,
    String confirm, {
    bool destructive = false,
  }) async {
    if (!_current) return false;
    final approved = await showLingferPlatformAlertDialog(
      context: context,
      title: title,
      message: text,
      confirmLabel: confirm,
      cancelLabel: '取消',
      isDestructive: destructive,
    );
    return approved == true && _current;
  }

  Future<void> _enable(
    LearningController ctrl,
    SyncPreview preview,
    SyncOptions options,
    bool copy,
  ) => _action(() async {
    if (!identical(_preview, preview)) return;
    if (preview.reset &&
        !await _confirm(
          '重新合并这台设备的记录？',
          '旧云端副本已被删除或重置。重新合并会把当前选中的本机资料再次上传，并替换旧的待发送操作。建议先导出记录。',
          '重新合并',
        )) {
      return;
    }
    if (!_current) return;
    // A used preview may not be submitted again, even after a network error.
    _preview = null;
    await ctrl.enable(
      preview,
      options,
      copyGuest: copy,
      confirmReset: preview.reset,
    );
  });

  Future<void> _erase(LearningController ctrl) => _action(() async {
    final info = await ctrl.preview();
    if (!_current) return;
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
    if (!_current) return;
    await ctrl.erase(info.generation!);
    if (_current) setState(() => _preview = null);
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
    if (!_current) return;
    final path = await FilePicker.platform.saveFile(
      dialogTitle: '保存学习记录',
      fileName:
          'lingfer-learning-${DateTime.now().millisecondsSinceEpoch}.json',
      bytes: utf8.encode(data),
    );
    if (_current && path != null) setState(() => _notice = '已导出本机学习记录。');
  });

  List<Widget> _content(
    LearningController ctrl,
    LingferPalette colors,
    bool working,
  ) {
    final preview = _preview;
    return [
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
          key: ObjectKey(ctrl),
          control: ctrl,
          onBack: _navigate,
          toTop: _toTop,
        )
      else if (preview == null)
        _LearningOverview(
          control: ctrl,
          working: working,
          onConflicts: () => _navigate(conflicts: true),
          onInspect: () => _inspect(ctrl),
          onErase: () => _erase(ctrl),
          onExport: () {
            if (_current && ctrl.journal != null) _export(ctrl.journal!);
          },
          onPause: _working
              ? null
              : () {
                  if (_current) ctrl.pause();
                },
          onSync: () {
            if (_current) ctrl.sync();
          },
        )
      else
        _LearningOptions(
          key: ObjectKey(preview),
          preview: preview,
          initial: ctrl.active ? ctrl.summary!.options : const SyncOptions(),
          working: working,
          onEnable: (options, copy) => _enable(ctrl, preview, options, copy),
          onBack: _navigate,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = ref.watch(learningControllerProvider);
    if (ctrl == null || !identical(ctrl, _openedAs)) return _stale();
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, child) {
        final colors = LingferAppTheme.paletteOf(context);
        final working = ctrl.busy || _working;
        return PopScope(
          canPop: !_showConflicts && _preview == null,
          onPopInvokedWithResult: (popped, _) {
            if (!popped && !_working) _navigate();
          },
          child: LingferBottomSheetShell(
            title: _showConflicts
                ? '处理同步记录'
                : _preview == null
                ? '学习同步'
                : '选择同步内容',
            maxHeightFactor: .93,
            trailing: working && ModalRoute.isCurrentOf(context) == true
                ? const CupertinoActivityIndicator()
                : null,
            child: SingleChildScrollView(
              controller: _scroll,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _content(ctrl, colors, working),
              ),
            ),
          ),
        );
      },
    );
  }
}
