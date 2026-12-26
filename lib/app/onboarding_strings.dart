abstract final class LingferWelcomeStrings {
  static const toShelf = '先去书架';
  static const previewNote = '试读不写入生词本';
  static const done = '完成';
  static const back = '上一步';
  static const leisure = '不备考，只是想读原著';
  static const openingFailed = '这篇暂时打不开，请重试或从书架导入本地文件。';
  static const saveFailed = '暂时无法保存选择，请重试。';
  static const sessionOnly = '引导完成状态未保存，下次打开时可能会再次显示。';
  static const retry = '重新加载短篇';
  static const empty = '暂时没有可用的内置短篇，请先去书架导入文件。';
  static String progress(int step) => '第 $step 步，共 3 步';
}
