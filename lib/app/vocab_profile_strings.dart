/// Plain-spoken copy constants for `L2 · 建立能解释、能改回的档案`.
abstract final class LingferProfileStrings {
  static const String undoKnownAction = '撤销认识';
  static const String undoKnownRestoreAction = '撤销认识（恢复正文提示）';
  static String markedKnownUndoToast(String word) => '已将「$word」标为认识';
  static const String undoShortAction = '撤销';

  static const String localArchiveCardTitle = '正文提示';
  static const String adaptiveGlossSettingTitle = '按学习记录调整词注';
  static const String adaptiveGlossOnHint = '开启后，反复查过或复习没记住的词会多一些提示，已掌握的词不再标注。';
  static const String adaptiveGlossOffHint = '关闭后，按选定的词汇等级标词，点过「我认识」的词不标。';

  static const String resetPersonalStatsAction = '重置个性化记录';
  static const String resetPersonalStatsSheetTitle = '重置个性化记录？';
  static const String resetPersonalStatsImpactDesc =
      '清空当前档案的英语查词和复习失误统计，阅读时将不再根据这些旧记录额外加提示。\n\n你收藏的生词、例句、背单词进度，以及点过「我认识」的词都会完整保留。';
  static const String resetPersonalStatsFailure = '重置失败，记录已保留。请重试。';
  static const String resetPersonalStatsScopeChanged = '当前档案已切换。请重新确认要重置的档案。';
  static const String resetPersonalStatsSynced =
      '开启学习同步后，生词和已认识词的统计重置也会同步到其他设备。';
  static const String confirmResetPersonalStats = '确认重置';
  static const String resetPersonalStatsDoneToast = '已重置个性化记录，生词本与背单词进度完好保留';
}
