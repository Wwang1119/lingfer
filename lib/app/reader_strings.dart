abstract final class LingferReaderStrings {
  static String ordinal(int index) => '目录第 $index 项';
  static const findChapter = '搜标题或 #序号';
  static const locateChapter = '定位当前章节';
  static const noChapters = '本书暂无章节目录。';
  static const noMatch = '没有找到匹配的章节。可输入 # 和目录序号直接定位。';
  static const bookmarkFail = '无法保存更改，请检查存储空间后重试。';
  static const reanchor = '为旧书签重新定位';
  static const pinHere = '定位到这里';
  static const moved = '书签已重新定位';
  static const removeTitle = '删除这条书签？';
  static const removeBody = '原文、高亮和生词都会保留。';
  static const removed = '书签已删除';
  static const bookmarks = '书签';
  static const retryMarks = '重新读取书签';
  static const goBack = '回到跳转前的位置';
  static const guide = '论文导读';
  static const guideDetail = '在本机查看章节、原文线索和图表';
  static const added = '已添加书签';
  static const pinned = '当前位置已有书签';
  static const addHere = '在这里添加书签';
  static const emptyMarks = '还没有书签。读到想回看的地方，就在这里标记。';
  static const unresolved = '旧排版位置待确认';
  static const pdfBookmark = '原版 PDF 书签';
  static const deleteBookmark = '删除书签';
  static String oldLabel({
    required bool resume,
    required bool page,
    required int number,
  }) => '${resume ? '旧版进度 · ' : ''}旧版第 $number ${page ? '页' : '段'}';
  static String moveMark(String label) =>
      '$label只记录了旧排版中的位置。确认将书签移到当前阅读位置？原编号会保留。';
  static String originalPage(int number) => '原版第 $number 页';
  static String reanchorHere(String line) => '$line · 点此重新定位';

  static const previousPage = '上一页';
  static const nextPage = '下一页';
  static String endLabel({required bool catalog}) =>
      catalog ? '已读完本版内容' : '已读完本书';

  static const ocrUnavailable = '图片文字识别失败，请换一张清晰的图片重试。';
  static const ocrUnsupported = '当前设备或版本不支持所选语言的识字，可切换原文语言后重试。';
  static const reselect = '重新框选';
  static const emptyBox = '未识别到文字';
  static const copyFailed = '未能复制，请重试。';
  static const cannotOpenPdf = '暂时无法打开原版 PDF，请重试。';
  static const returnToShelf = '回到书架';
  static String retryPdfPage(int page) => '第 $page 页加载失败，点此重试';
}
