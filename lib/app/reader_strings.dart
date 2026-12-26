abstract final class LingferReaderStrings {
  static const ocrUnavailable = '图片文字识别失败，请换一张清晰的图片重试。';
  static const ocrUnsupported = '当前设备或版本不支持所选语言的识字，可切换原文语言后重试。';
  static const reselect = '重新框选';
  static const emptyBox = '未识别到文字';
  static const copyFailed = '未能复制，请重试。';
  static const cannotOpenPdf = '暂时无法打开原版 PDF，请重试。';
  static const returnToShelf = '回到书架';
  static String retryPdfPage(int page) => '第 $page 页加载失败，点此重试';
}
