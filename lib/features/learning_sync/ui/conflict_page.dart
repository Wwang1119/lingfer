part of 'learning_sheet.dart';

typedef _Decision = ({
  LearningConflict conflict,
  String title,
  String detail,
  bool matched,
  bool canKeep,
});

typedef _Group = ({List<_Decision> items, ConflictCursor? next});

String _location(SyncMap data) {
  final page = data['page'] as int?;
  if (page != null) {
    final percent = ((data['fraction'] as num) * 100).round();
    return '第 ${page + 1} 页，页内 $percent%';
  }
  return '第 ${(data['section'] as int) + 1} 章，全文第 ${(data['paragraph'] as int) + 1} 段';
}

Future<_Group> _loadGroup(
  LearningJournal journal,
  ConflictCursor? after,
) async {
  const size = 4;
  final conflicts = await journal.conflicts(limit: size + 1, after: after);
  final result = <_Decision>[];
  for (final c in conflicts.take(size)) {
    final remote = c.remote;
    final payload = remote?.payload;
    final position = c.kind == 'position';
    final match = position && remote != null && payload != null
        ? await journal.matchPosition(remote)
        : null;
    final name = c.key.split('@').first.replaceFirst('en:', '');
    final title = position
        ? match?.book.title ?? '需要原书 · ${c.key.split(':').last.substring(0, 8)}'
        : name;
    var canKeep = !c.review && remote != null;
    final String detail;
    if (payload == null) {
      final sentence = await journal.localExample(c);
      detail = c.kind == 'example' && remote == null
          ? '云端已无关联词条。采用云端会删除本机这条例句，建议先导出需要保留的资料。'
          : sentence == null
          ? '另一台设备已删除这条记录。'
          : '另一台设备已删除这条例句。\n本机原句\n$sentence';
    } else if (c.removesCard) {
      detail = '云端仅保留“认识”标记。采用云端会移除本机词卡、例句和复习计划。';
    } else if (position) {
      final local = match == null ? null : await journal.localPosition(c);
      final next = match == null
          ? '请先从书架导入同一版文件。版本或段落不同会保留本机位置。'
          : local == null
          ? '本机还没有阅读位置，可选择从这里继续。'
          : '本机读到${_location(local)}。回读前文也会被保留。';
      canKeep = local != null;
      detail = '上次在另一台设备读到${_location(payload)}。\n$next';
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
      canKeep: canKeep,
    ));
  }
  return (
    items: result,
    next: conflicts.length > size ? result.last.conflict.cursor : null,
  );
}
