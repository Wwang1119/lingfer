abstract final class LingferShelfStrings {
  static String resumeLabel(String title, String author, String percent) => [
    '继续阅读《$title》',
    if (author.trim().isNotEmpty) author.trim(),
    '阅读进度 $percent',
  ].join('，');
  static const retryRestore = '重试恢复';
  static const restoreFailed = '暂时无法读取旧版迁移记录，请检查存储空间后重试。';
  static const noticeFailed = '暂时无法保存这次选择，请稍后重试。';
  static const gotIt = '知道了';
  static const loadFailed = '暂时无法读取本机书架。请检查存储空间，再试一次。';
  static const retryShelf = '重新读取书架';
  static const filePickerFailed = '无法打开系统文件选择器，请稍后重试。';
  static const importFailed = '导入失败，请检查文件后重试。';
  static const missingTitle = '请填写书名。';
  static const renameFailed = '未能保存，请重试。若书籍已更改，请重新打开编辑页。';
  static const deleteFailed = '暂时无法删除这本书，请稍后重试。';
  static const cameraDenied = '请在系统设置中允许语渡访问相机后再试。';
  static const galleryDenied = '请在系统设置中允许语渡访问相册后再试。';
  static const missingCamera = '当前设备未检测到可用相机，可改用“从相册选取”。';
  static const cameraFailed = '无法打开相机，请改用“从相册选取”重试。';
  static const galleryFailed = '无法打开相册，请稍后重试。';
  static const noScanText = '没有识别到文字，请核对原文语言或换一张清晰的图片。';
  static const lostSelection = '上次选图被中断，图片已不可用。请重新选择。';
  static const recoveredPreview = '核对图片';
  static const skipRecovered = '放弃恢复';
  static String recoveredNote(int count, int missing, {required bool append}) {
    final action = append ? '追加扫描' : '选图';
    final expired = missing > 0 ? '，另有 $missing 张已失效' : '';
    return '上次$action被中断，找回了 $count 张图片$expired。请先核对顺序，确认后才会开始识字。';
  }

  static String recoveredAppend(String title) => '将追加到《$title》。';
  static const recoveredAppendMissing = '原扫描读物已不在书架。你可以将这些图片导入为新读物。';
  static const recoveredRetry = '未能读取原书架。请稍后重新核对图片。';
  static String inspectPhoto(int page) => '放大查看第 $page 张图片';
  static String photoPage(int page, int total) => '第 $page / $total 张';
  static String movePhoto(int page, bool earlier) =>
      '将第 $page 张图片${earlier ? '前移' : '后移'}一页';
  static const orderPhotos = '长按拖动可调序，轻点图片可放大。';
  static const unreadablePhoto = '图片暂时无法打开。请返回预览，移除后重新选择。';
  static String removePhoto(int page) => '移除第 $page 张图片';
  static const appendScan = '追加扫描页';
  static const scanChanged = '识字设置或书架已切换，请重新选择图片。';
  static const appendLost = '原读物已变更，请从书架重新打开。';
  static const appendView = '查看新增页';
  static const partialTitle = '部分图片未识别到文字';
  static const continueScan = '导入其余页面';
  static String partialMessage(List<int> missing, int readable) {
    final numbers = missing.take(8).join('、');
    final more = missing.length > 8 ? '等 ${missing.length} 张图片' : '张图片';
    return '第 $numbers $more没有识别到文字。继续将跳过这些图片，按原顺序导入其余 $readable 页。';
  }

  static String appended(int pages) => '已追加 $pages 页，保留了原来的阅读位置。';
  static String appendPreview(int count) => '已选 $count 张，按顺序追加到当前读物末尾。';
  static String appendConfirm(int count) => '开始追加（$count 页）';
  static String scanLanguage(
    String language, {
    required bool cleanup,
    required bool other,
  }) {
    if (other) return '本机识字支持的文字因系统而异，请核对原文语言。';
    return cleanup
        ? '原文语言为$language。识字在本机完成，英文结果会联网清洗。'
        : '按原文语言「$language」在本机识字。';
  }

  static const scanFailed = '拍照识字失败，请换清晰照片重试。';
  static String scan(int done, int total) => '正在识字导入 $done / $total 页…';
  static String scanTitle(DateTime date) =>
      '拍照读物 ${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  static String manage(String title) => '管理《$title》';
  static String deletionPrompt(String title, String message) =>
      '《$title》\n$message';
  static String restoreBook(String name) => '《$name》尚未恢复，请检查存储空间和原文件后重试。';
  static String restoreOthers(int count) => '另有 $count 项尚未恢复。';
  static String preserved(List<String> files, {required bool scan}) {
    final names = files.take(2).map((name) => '《$name》').join('、');
    final suffix = files.length > 2 ? '等 ${files.length} 份文件' : '';
    final next = scan
        ? '旧扫描册中部分页面缺少文字，可在书架中重新导入原图识别。'
        : '可转为 PDF、EPUB 或 TXT 后重新导入。';
    return '已保留 $names$suffix 的原文件。$next';
  }
}

abstract final class LingferCatalogStrings {
  static const search = '书名或作者';
  static const listingFailed = '暂时无法读取书目，你仍然可以导入本地文件。';
  static const reload = '重新加载';
  static const addFailed = '加入书架失败，请检查存储空间后重试。';
  static const empty = '暂无精选原著';
  static const noMatch = '没有找到匹配的书';
  static const clear = '清空搜索和筛选';
  static const sampleHint = '查看开头并试读';
  static const sample = '试读开头';
  static const oldEdition = '已收藏旧版选读，可另存完整版';
  static const oldEditionDetail = '旧版选读会保留。能唯一匹配原文的进度、书签和高亮会复制到完整版。';
  static const back = '‹  返回书目';
  static const read = '继续阅读';
  static const add = '加入书架并阅读';
  static const fetch = '下载并阅读';
  static const adding = '正在加入书架…';
  static const fetching = '正在下载并校验…';
  static String byTranslator(String name) => '英译  $name';
  static String chapters(int count) => '$count 节';
  static String tier(String words, String tier) => '$words  ·  $tier参考';
  static String estimate(String tier, int perThousand) =>
      '难度参考  $tier。按本机词典估算，全文每千词约有 $perThousand 个四级以上、带释义的词次。';
  static String filters(int count) => count == 0 ? '筛选' : '筛选 $count';
  static const quick = ['全部', '一口气读完', '分章慢读'];
}
