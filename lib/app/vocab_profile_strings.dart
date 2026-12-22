/// Plain-spoken copy constants for `L2 · 建立能解释、能改回的档案`.
abstract final class LingferProfileStrings {
  static const String undoKnownAction = '撤销认识';
  static const String undoKnownRestoreAction = '撤销认识（恢复正文提示）';
  static String markedKnownUndoToast(String word) => '已将「$word」标为认识';
  static const String undoShortAction = '撤销';

  static const String localArchiveCardTitle = '正文提示';
  static const String adaptiveGlossSettingTitle = '按学习记录调整词注';
  static const String adaptiveGlossOnHint =
      '开启后：你反复查过或复习没记住的词会自动加上提示，已经背熟的词不再打扰';
  static const String adaptiveGlossOffHint =
      '关闭时：只按上面选的词汇等级标词，点过「我认识」的词不标';

  static const String resetPersonalStatsAction = '重置个性化记录';
  static const String resetPersonalStatsSheetTitle = '重置个性化记录？';
  static const String resetPersonalStatsImpactDesc =
      '清空「哪些词你最近反复查过、复习没答上来」的临时记录，看书时不再根据这些记录额外加提示。\n\n你收藏的生词、例句、背单词进度，以及点过「我认识」的词都会完整保留。';
  static const String confirmResetPersonalStats = '确认重置';
  static const String resetPersonalStatsDoneToast =
      '已重置个性化记录，生词本与背单词进度完好保留';
}
