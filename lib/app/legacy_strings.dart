abstract final class LegacyStrings {
  static const title = '取回旧版文件';
  static String entry(int count) => '取回旧版文件（$count）';
  static const introduction = '请从旧版记录中选择文件。保存副本不会移动或删除原件。';
  static const document = '保存原文件副本';
  static const scanDetail = '按原页码保存或重新识别';
  static const docHint =
      '请在系统窗口选择可信位置，副本不会额外加密。若要在语渡阅读，可将副本转为 PDF、EPUB 或 TXT 后重新导入。';
  static const unavailable = '未找到安全可读取的原件。请在系统“文件”或原来的导入位置查找。语渡没有移动或删除它。';
  static const loadFailed = '暂时无法读取旧文件。请确认原件仍在本机，稍后重试。';
  static const failed = '未能确认副本已完整保存。请检查原件和目标位置的可用空间，语渡未改动原件。';
  static const save = '保存副本';
  static const saving = '等待选择保存位置或写入完成…';
  static const saved = '已保存副本，原件仍在本机。';
  static const cancelled = '已取消保存，原件仍在本机。';
  static const missingPage = '找不到这一页的原图';
  static String scanSummary(int count, int total) =>
      '已找到 $count / $total 页原图。每次只另存所选图片，不包含扫描册清单。请在系统窗口选择可信位置。';
  static String page(int number) => '第 $number 页';
  static String pageSaved(int number) => '已保存第 $number 页的原图副本。';
  static const recognize = '在本机重新识字';
  static const restoreTitle = '用原图生成文字副本？';
  static String restoreInfo(int count, int total, String language) =>
      '按原页码识别现有的 $count 页图片，共 $total 页。缺图页会跳过。仅在本机生成文字副本，保留旧书和原图，无需联网。\n\n$language';
  static const start = '开始识字';
  static const recovered = '已在书架保留识字副本。相同结果只保留一份。';
  static const noChange = '已取消识字，原图和原书未改动。';
  static String copyTitle(String label) => '$label · 识字副本';
  static const exportStopped = '已切换书架，请返回游客书架再取回文件。';
  static const close = '返回文件列表';
  static const retry = '重新读取';
  static const folderImported = '旧版导入目录';
  static const folderScans = '旧版扫描目录';
  static const folderDocuments = '本机文稿';
}
