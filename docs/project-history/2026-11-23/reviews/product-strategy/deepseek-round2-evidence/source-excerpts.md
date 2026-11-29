# 对具体工程表述的补充原文（不重贴全包）

来源：统一审计快照SHA256 4c2e41c68cdb547a897d576b4db081ec0a0f0b5dd4d7f07806f88485029ce3d2；仓库SHA 54ffd35e205e3e8fd7ad18e1310af13333487f1d。下面保留原始摘录中的省略/注释，不冒充完整仓库文件。

## 审计文档L80-L124
### 4.1 导入与内置阅读

| 能力 | 状态 | 依据 |
| --- | --- | --- |
| 导入 TXT / EPUB / PDF / DOCX | 代码支持 | `companion_shell.dart` 的 `allowedExtensions` |
| 书架也接受图片扩展名 | 代码支持 | `book.dart` 的扩展名正则含 png/jpg/heic/webp |
| TXT：UTF-8，失败再 GBK | 代码支持 | `BookTextService._decodeTxtBytes` |
| EPUB：先读 spine，失败再走 epubx 章节；抽不出正文就抛错，文案指向截图阅读 | 代码支持 | `_readEpub` / `_readEpubSpine` |
| DOCX：`docx_to_text` | 代码支持 | `_decodeByExtension` |
| PDF **整本抽文本** | 代码不支持 | `BookTextService._decodeByExtension` 没有 `.pdf` 分支，非 epub/docx 都当 TXT 解码 |
| PDF **阅读器里选中文字再翻译** | 代码支持，依赖 PDF 自己有文字层 | `PdfReaderPage._onTextSelectionChanged` 使用 Syncfusion `selectedText` |
| 扫描版/不可选 PDF、图片 EPUB | 半成品 | 抽文本会空或失败；另有相册/相机扫描页，不是 PDF 渲染器内部的 OCR |
| 内置公版 TXT | 代码支持 | `pubspec.yaml` assets：Alice、福尔摩斯、傲慢与偏见 `.txt` |
| 目录数据里还有中文 EPUB 路径 | 半成品/静态推断 | `catalog_data.dart`、`catalog_tab.dart` 写了 `assets/books/*.epub`；本次 `pubspec.yaml` 的 assets 列表没有这些 epub。文件是否在别的未跟踪目录，本审计未把它们当已打包资产 |

摘录（EPUB 没有正文时的明确失败，而不是假装能读图）：

```92:116:lib/services/book_text_service.dart
Future<String> _readEpub(List<int> bytes) async {
  final spineText = _readEpubSpine(bytes);
  if (spineText.trim().isNotEmpty) return spineText;
  // ...
  if (result.isEmpty) {
    throw const BookReadException('这本 EPUB 没有可提取的正文，可能是图片书或文件不完整。请换一份文字版资料。');
  }
  return result;
}
```

永久链接：https://github.com/Wwang1119/lingfer/blob/54ffd35e205e3e8fd7ad18e1310af13333487f1d/lib/services/book_text_service.dart#L92-L116

PDF 只在用户选出非空文字后才打开玻璃面板：

```49:64:lib/screens/reading/pdf_reader_page.dart
void _onTextSelectionChanged(PdfTextSelectionChangedDetails details) {
  final raw = details.selectedText;
  if (raw == null) { /* 清掉待译选区 */ return; }
  final text = raw.trim();
  if (text.isEmpty) { /* 同样清掉 */ return; }
  _pendingSelectedText = text;
```

https://github.com/Wwang1119/lingfer/blob/54ffd35e205e3e8fd7ad18e1310af13333487f1d/lib/screens/reading/pdf_reader_page.dart#L49-L64

已测证据：`test/library_samples_test.dart`、`test/book_reader_ui_test.dart` 等针对文字书和 UI。没有在本审计里执行。真机未知，包括 Fold5 上某本小说 PDF 能不能选出字。

## 审计文档L168-L206
### 4.3 Overlay 与手势归属（只存在于 Android 产品树）

`54ffd35` 的设计是：平时不在页面上画 译、刻度或词芯片。段落热区是第一行旁的隐形窗口。手指按下可以出现一根发线，滑动超过 slop 则不打开译文。译文打开时，按**每一 OCR 行**铺很浅的纸色，并稍微压暗其余画面；`hide()` 拆掉这层以便干净 OCR。

代码把「旗标」和「阅读器真的滚动」拆开写了：

```633:656:android/app/src/main/kotlin/com/wang/lingfer/screen/ParagraphAnnotations.kt
/**
 * A settled tap opens the note. Past the slop this view does not click.
 * NOT_TOUCHABLE and SLIPPERY are requested afterwards. Nothing here shows that
 * the reader received the rest of the swipe.
 */
if (tap.scrolling) {
  params.flags = params.flags or WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or OVERLAY_FLAG_SLIPPERY
  windows.updateViewLayout(view, params)
}
```

https://github.com/Wwang1119/lingfer/blob/54ffd35e205e3e8fd7ad18e1310af13333487f1d/android/app/src/main/kotlin/com/wang/lingfer/screen/ParagraphAnnotations.kt#L633-L656

`OVERLAY_FLAG_SLIPPERY` 是常量 `0x20000000`（`OverlayReading.kt`），不是公开 SDK 名。静态推断：这是在请求系统把后续指针交出去；单测只能看到旗标位和「没有打开卡片」。

洗色层本身是 `FLAG_NOT_TOUCHABLE`，避免整屏窗口吃掉滑动。`hide()` 去掉洗色和热区，留下译文卡片：

```564:568:android/app/src/main/kotlin/com/wang/lingfer/screen/ParagraphAnnotations.kt
fun hide() {
  page = null
  if (marks.isNotEmpty() || wash != null) mutate {
    removeMarks()
    removeWash()
  }
}
```

https://github.com/Wwang1119/lingfer/blob/54ffd35e205e3e8fd7ad18e1310af13333487f1d/android/app/src/main/kotlin/com/wang/lingfer/screen/ParagraphAnnotations.kt#L564-L568

窄屏卡片宽度上限是安全区的 46%（宽屏 40%），并先找不压住原段的空位；找不到才落到会盖住原文的回退。这是 `54ffd35` 相对 `e1ac674` 的增量。真机未知，Fold5 上是否真的让英文保持可读没有照片。

已测证据：`ParagraphAnnotationsTest.kt`、`NativePanelUiInstrumentation.kt`、以及 JVM 可跑的 `verifyOverlayReadingRules()`。本审计未执行它们。先前实现会话曾在无 Android SDK 的环境里只跑过规则函数，那不是本次审计的复跑，也不能当成 Fold5。
