# 语渡能力审计事实包（只读）

审计时间以本会话读取远端为准。本文件不是真机验收，也不是产品决定。外部模型应只依据下面的 SHA、路径和摘录复核，不要用旧记忆里的 译标、整栏轨道或「浮层已经能把滑动交还给阅读器」替代当前代码。

仓库：https://github.com/Wwang1119/lingfer

本审计没有改代码、没有 commit、没有 push、没有开新 PR、没有合并、没有改 PR #1 的描述或代码。

## 0. 紧凑摘要

远端 `origin` 在本次 `git fetch` / `git ls-remote --heads origin` 里只有三条分支。默认分支 `main` 不是当前读屏产品。当前可复核的最新产品树是未合并 PR #1 的 head `54ffd35`，它包含功能分支 `ca271a0` 的 Flutter/iOS/Android 2.1.1 实现，再加 3 个只动 Android 浮层的提交，版本号写成 `2.1.2+16`。`54ffd35` 没有合并进 `feat/screen-reading-redesign`，更没有进入 `main`。

远端不等于用户电脑上未推送的工作区。本审计看不到那台机器的未推送提交。

双端已经有的、相对完整的闭环是：**文字可提取的书（TXT/EPUB/DOCX，以及 PDF 里用户能选中的文字）在语渡自己的阅读器里查词/翻译，词汇可本地收藏和按固定间隔复习。** 屏幕图片和照片的 OCR 在本机做。联网讲解固定走调用方配置的代理，模型名写死 `deepseek-chat`。

硬限制：

- Android 没有无障碍服务。读其他 App 靠 MediaProjection 截帧 + `TYPE_APPLICATION_OVERLAY`。窗口一旦在 `ACTION_DOWN` 时成为触摸目标，代码自己写明：之后设置 `FLAG_NOT_TOUCHABLE` / `FLAG_SLIPPERY` **不能证明**底下的阅读器滚了。
- iOS 没有同类坐标浮层。随屏能力是 ScreenCaptureKit 的系统内容选择器 + Vision OCR，结果画进 AVKit 画中画视频帧和 Live Activity 摘要。没有 ReplayKit Broadcast Upload 扩展。
- 扫描版 PDF、图片书、其他 App 里不能选中的小说，不在「抽出正文再排版」这条路上。代码对抽不出文字的 EPUB 会失败并提示改走截图阅读。PDF 阅读器只接 Syncfusion 的选区回调，没有把整本 PDF 抽成书页文本。
- 继续把「透明浮层既截获点击又无冲突把滑动透传」当成通解，和当前窗口模型冲突。原生菜单也只覆盖语渡自己发起的会话，不是任意阅读器的通解。

更值得当作最小核心、而代码里零件已经存在的路线：用户在卡住时把一页送进语渡（系统截图、分享图片/文字，或已经授权的屏幕帧）→ 本机 OCR → 语渡内的静态译文/词条。不要再加一种贴在原文坐标上的常驻标记。

## 1. 基线：SHA、分支、时间

本次读取远端 heads（`git ls-remote --heads origin`）只有：

| 远程 ref | 角色 | 完整 SHA | 提交时间（git 原始时区） | 版本（该提交的 `pubspec.yaml`） |
| --- | --- | --- | --- | --- |
| `refs/heads/main` | GitHub 默认分支。`origin/HEAD` 指向它 | `3363596398d9c1fd89c8f6799f5af25b7cdf31ce` | `2026-11-08 23:53:09 +0800` | `1.2.9+1`，描述仍是「面向 iOS/macOS 的 AI 伴读」 |
| `refs/heads/feat/screen-reading-redesign` | 读屏产品功能分支，PR #1 的 base | `ca271a089845fe5ea849ebdbc6b6f06104692409` | `2026-11-20 00:02:47 +0800` | `2.1.1+15` |
| `refs/heads/cursor/fold-overlay-reading-c116` | PR #1 head，未合并 | `54ffd35e205e3e8fd7ad18e1310af13333487f1d` | `2026-11-20 04:43:07 +0000` | `2.1.2+16` |

PR #1（读取 `gh pr view 1`）：

- URL：https://github.com/Wwang1119/lingfer/pull/1
- 状态：`OPEN`，不是 draft
- base：`feat/screen-reading-redesign`
- head：`cursor/fold-overlay-reading-c116` @ `54ffd35e205e3e8fd7ad18e1310af13333487f1d`
- `updatedAt`：`2026-11-20T04:43:23Z`
- 相对 `ca271a0` 的三个提交都在 `2026-11-20`，只改 Android 浮层、`pubspec.yaml` 版本号和 `tool/overlay_reading_render.kt`：
  - `2d955dc5acc806d17b8fca3a397cea8c20d4e108` `2026-11-20T04:06:36Z`
  - `e1ac674680af94e81d7a8c01138f53a86f7367dd` `2026-11-20T04:23:04Z`
  - `54ffd35e205e3e8fd7ad18e1310af13333487f1d` `2026-11-20T04:43:07Z`

`git diff --stat origin/feat/screen-reading-redesign...origin/cursor/fold-overlay-reading-c116` 是 11 个文件、+1315/−284。没有 iOS、没有 Flutter `lib/`。因此：**iOS 与 Flutter 在 `54ffd35` 与 `ca271a0` 上内容相同；Android 浮层以 `54ffd35` 为准。** 下文链接用 `54ffd35`，因为这是远端最新产品树，且包含未改文件。

`main` 相对 `feat` 不是「少几篇文档」。`git diff --stat origin/main...origin/feat/screen-reading-redesign` 约 375 个文件、+60035/−2202。`main` 的应用描述和版本仍是 1.2.9。把 `main` 当成现在的语渡读屏实现是错的。

本工作区检出在 `54ffd35`，与上面的 PR head 一致。这只说明**这份云端工作区**等于该远程分支，不说明用户自己的电脑没有更晚的未推送修改。

## 2. 证据等级

下文每一项用这些词，不要混用：

- **代码支持**：当前 SHA 里有可执行路径，能从入口追到实现。
- **半成品**：有类型、界面或调用，但主路径断着、只覆盖一部分输入，或作者在代码注释里写明未证明。
- **静态推断**：从 API 选择和分支推出来的平台限制，不是跑出来的。
- **已测证据**：仓库里有对应该行为的测试源码。本审计没有重跑 Flutter、Android instrumentation 或 iOS XCTest。
- **真机未知**：没有在本次审计中操作 Fold5、iPhone 或其他设备。仓库文档里的 TestFlight/真机句子**不**计为本次证据。
- **文档声称**：`docs/` 里的叙述。可作背景，不能代替源码。

## 3. 架构（当前产品树）

单仓 Flutter。Android 读屏和 OCR 在 `android/app/src/main/kotlin/com/wang/lingfer/`。iOS 读屏、Vision、分享扩展、Live Activity 在 `ios/Runner`、`ios/LingferShare`、`ios/LingferActivity`、`ios/Shared`。业务 UI 在 `lib/features/companion/` 与 `lib/screens/`。

平台通道：

- Android：`lingfer/screen_reader`、事件 `lingfer/screen_reader_events`、图片 OCR `lingfer/image_ocr`。
- iOS：`lingfer/share_reader`、事件 `lingfer/apple_screen_reader_events`。Flutter 在 `lib/features/companion/screen_reader_bridge.dart` 按平台二选一。

`ScreenReaderBridge.supported` 只在 Android 为 true（悬浮窗权限那条）。`supportsLiveCapture` 在 Android 或 iOS 为 true。没有第三套桌面读屏实现；macOS 工程存在，但是 Flutter 壳，不在本事实包的读屏主路径里。

## 4. 分项

状态列里的「已测证据」只表示测试文件存在。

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

### 4.2 截图 / 屏幕读取

| 能力 | 状态 | 依据 |
| --- | --- | --- |
| Android 其他 App 画面 | 代码支持到「系统授权后的 MediaProjection 虚拟屏」 | `MainActivity` 发 `createScreenCaptureIntent`；`ScreenReaderService` `createVirtualDisplay` |
| Android 无障碍读节点/注入手势 | 代码不支持 | `AndroidManifest.xml` 无 `AccessibilityService`；全仓 `AccessibilityService` 无匹配 |
| Android 悬浮窗 | 代码支持 | `SYSTEM_ALERT_WINDOW`，启动前 `Settings.canDrawOverlays` |
| iOS 其他 App 画面 | 代码支持到「ScreenCaptureKit 内容选择器 + SCStream」 | `LiveScreenCapture.swift` 的 `SCContentSharingPicker` / `SCStream`。需要 iOS 16+ 编译分支 |
| iOS ReplayKit 广播上传扩展 | 代码不支持 | `ios/` 下无 Broadcast Upload target，无 `RPBroadcast` 引用 |
| 相册/相机图片 OCR | 代码支持 | `ScanReaderPage` + `native_image_ocr.dart`；Android `ImageOcrChannel`；iOS `VisionOcrPlugin` |
| 分享扩展收文字或图片 | 代码支持 | `ShareViewController.readSharedInput`：JS 预处理结果、纯文本，或图片再 Vision |

Android 启动读屏：

```50:59:android/app/src/main/kotlin/com/wang/lingfer/MainActivity.kt
"start" -> {
  if (!Settings.canDrawOverlays(this)) {
    result.error("OVERLAY_REQUIRED", "请先允许语渡显示悬浮窗。", null)
  } else {
    val manager = getSystemService(MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
    startActivityForResult(manager.createScreenCaptureIntent(), 8134)
  }
}
```

https://github.com/Wwang1119/lingfer/blob/54ffd35e205e3e8fd7ad18e1310af13333487f1d/android/app/src/main/kotlin/com/wang/lingfer/MainActivity.kt#L50-L59

iOS 选中系统分享的画面后才 `SCStream.startCapture`：

```1353:1366:ios/Runner/LiveScreenCapture.swift
private func startCapture(with filter: SCContentFilter) {
  let config = SCStreamConfiguration(); config.width = 1080
  let next = SCStream(filter: filter, configuration: config, delegate: self)
  try next.addStreamOutput(self, type: .screen, sampleHandlerQueue: sampleQueue)
  next.startCapture { ... }
}
```

https://github.com/Wwang1119/lingfer/blob/54ffd35e205e3e8fd7ad18e1310af13333487f1d/ios/Runner/LiveScreenCapture.swift#L1353-L1366

静态推断：两条都不是「静默后台盯着微信/阅读器」。Android 要每次会话的系统录屏授权加悬浮窗；iOS 要内容分享选择器。真机未知。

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

### 4.4 iOS 广播 / PiP / 分享扩展

不要把 Android 浮层能力套到苹果上。

| 能力 | 状态 | 依据 |
| --- | --- | --- |
| 系统级「语渡广播」扩展 | 代码不支持 | 无 broadcast target |
| 用户选择的屏幕流 | 代码支持 | 上一节 `SCStream` |
| 画中画 | 代码支持，但是 **AVKit 样本缓冲视频**，内容是语渡画出来的译文/词卡帧 | `AVPictureInPictureController.ContentSource(sampleBufferDisplayLayer:)`，`enqueue(sample)` |
| 画中画自动拉起 | 半成品/代码写明失败路径 | `startPictureInPicture()` 在不支持时改口通知中心；启动超时会提示点「显示翻译浮窗」 |
| Live Activity / 灵动岛摘要 | 代码支持 | `ios/LingferActivity/ReadingActivityWidget.swift`，`UIBackgroundModes` 含 `audio` 与 `screen-capture` |
| 分享扩展 | 代码支持文字与图片 | 见下。只分享链接且没有正文时失败 |
| 坐标对齐到微信/阅读器原文上的可点卡片 | 代码不支持 | 没有 Android `WindowManager` 等价物。PiP 是系统视频窗 |

PiP 喂的是合成帧，不是对方 App 的原始画面：

```1294:1300:ios/Runner/LiveScreenCapture.swift
CMSampleBufferCreateReadyWithImageBuffer(...)
if #available(iOS 17.0, *) {
  previewLayer.sampleBufferRenderer.enqueue(sample)
} else { previewLayer.enqueue(sample) }
```

https://github.com/Wwang1119/lingfer/blob/54ffd35e205e3e8fd7ad18e1310af13333487f1d/ios/Runner/LiveScreenCapture.swift#L1294-L1300

分享扩展：

```30:58:ios/LingferShare/ShareViewController.swift
// property list（Safari 预处理文本）→ plain text → image（Vision）→ attributed text
// 否则：当前 App 只分享了链接，没有提供正文
```

https://github.com/Wwang1119/lingfer/blob/54ffd35e205e3e8fd7ad18e1310af13333487f1d/ios/LingferShare/ShareViewController.swift#L30-L58

`docs/` 里有多份 PiP/TestFlight 叙述（例如首次自动 PiP 仍失败、后来某些导航通过）。那些是**文档声称**。本审计没有打开设备，也不把文档数字写成新的通过记录。代码里的超时和「未能自动打开」文案说明自动 PiP 在实现上仍是会失败的路径。真机未知。

### 4.5 OCR、分段、对齐

| 端 | 引擎 | 分段 | 状态 |
| --- | --- | --- | --- |
| Android 屏幕与图片 | ML Kit（拉丁/中/日/韩/天城文）+ 语言识别 | `OcrPage.groupParagraphs` / `readingParagraphs`；`54ffd35` 另有遮罩、状态栏碎词、粘在浮层上的短碎片过滤 | 代码支持。ML Kit 对真实截图的效果是真机未知 |
| iOS | Vision `VNRecognizeTextRequest`，`.accurate` | `NativeReadingModel` / `ReadingPassages`，注释写明 UTF-16 与 Vision 对齐 | 代码支持。真机未知 |
| 浮层自读 | Android 在送识别前用附近纸色涂掉自家窗口，并在识别后丢弃命中遮罩的框 | `NativeOcrEngine.maskOverlayPixels`、`OcrPage.suppressOverlayNoise` | 代码支持 + 单测级已测证据（像素与规则）。**不是**对一张真截图跑 ML Kit 的证据 |
| 书内选区 | 不 OCR，直接用选中字符串 | PDF/阅读器 | 代码支持，仅当平台给出选区 |

Android 注释写明：只靠识别后的框测不准「文档词和浮层词粘在一起」，所以要先涂像素。残留风险在 PR 描述里也写了：略擦到遮罩边缘的较长词、恰好 5 个字母的碎片、涂色范围外的抗锯齿，仍可能留下来。本审计同意这是代码未关闭的缺口，而不是已解决。

### 4.6 查词、翻译、模型

| 项 | 状态 |
| --- | --- |
| 模型名 | 代码写死 `deepseek-chat`。Flutter `ai_translation_service.dart` 约第 132 行；Android `MultilingualTranslator.kt` 第 183 行 |
| 传输 | 调用方传入的 `proxyUrl`。Android 用 `X-App-Secret` 头。空 URL 或空 secret 直接抛「未配置」。本审计不摘录任何真实 secret |
| 书内模式 | 抽词（考试等级/离线词表）或整页/段落翻译。相同语言会被拒绝 |
| 屏幕模式 | `readingMode`：`learning`（词）或 `translation`（段）。Flutter `configure` 写入 Android `lingfer_screen` preferences |
| 离线词义 | 英语考试词表：Flutter `assets/data/vocabulary.json` + `VocabularyEngine`；Android `OfflineVocabulary`；分享扩展 `OfflineLexicon.swift` |
| 其他语言的讲解 | 需要联网同意后的代理。同意撤销后代码路径要求已缓存段落仍可读、不得再为缺段发请求（测试源码如此声称） |

同意文案把数据流写死了，并承认云端留存未核实：

```23:27:lib/services/ai_consent_store.dart
'联网翻译、词汇筛选、文字整理和语境讲解会把对应 OCR 文字、原文选段、词语及上下文，'
'通过腾讯云中转发送给 DeepSeek 处理。... 屏幕图片和照片在本机识别，不随这些 AI 请求上传。'
'腾讯云和 DeepSeek 的实际云端留存规则尚未核实'
```

https://github.com/Wwang1119/lingfer/blob/54ffd35e205e3e8fd7ad18e1310af13333487f1d/lib/services/ai_consent_store.dart#L23-L27

费用：仓库内没有应用内购、没有按次计价 UI。费用是代理/DeepSeek 账户侧的事，应用只发请求。静态推断。真机账单未知。

### 4.7 词汇收藏与复习

- 收藏列表进 SharedPreferences / iOS App Group 一类本地存储（`saved` JSON）。代码支持。
- `ReviewProgress.grade`：`again` 10 分钟；`remembered`/`easy` 用 1/3/7/14/30/60 天。这不是完整 SM-2，是固定阶梯。代码支持。
- 注释写明：复习自评不会悄悄把词从阅读辅助里删掉。熟词是另一份 `known` 集合。
- 已测证据：`test/review_flow_test.dart`、`test/vocabulary_engine_test.dart`。本审计未跑。真机未知。

### 4.8 离线、缓存、隐私、权限、首用

| 项 | 状态 |
| --- | --- |
| 翻译缓存 | `reader_translation_cache.dart` 与 Android/iOS 内存或 preferences 缓存。测试源码要求同段不重复请求。代码支持 + 已测证据（未复跑） |
| 屏幕图 | 同意文案：图留在本机 OCR。代码路径是 ML Kit / Vision，本地。静态推断与文案一致；没有在本审计里抓包 |
| 首用 Android | 悬浮窗设置页 + 系统录屏对话框。缺一则 `start` 失败 |
| 首用 iOS | 相机/相册用途字符串；读屏另要 ScreenCaptureKit 选择器和画中画/实时活动的系统许可。Info.plist 的后台模式是 `screen-capture` 和 `audio` |
| 联网 AI 开关 | 版本化同意，和系统屏幕共享许可分开。iOS 注释写 App Group 为准。关了仍可看已保存结果和离线词义 |

Android 权限清单只有：INTERNET、CAMERA、SYSTEM_ALERT_WINDOW、FOREGROUND_SERVICE、FOREGROUND_SERVICE_MEDIA_PROJECTION、POST_NOTIFICATIONS。没有无障碍，没有查询全部应用的特殊许可。

https://github.com/Wwang1119/lingfer/blob/54ffd35e205e3e8fd7ad18e1310af13333487f1d/android/app/src/main/AndroidManifest.xml#L1-L37

### 4.9 测试覆盖（仓库内有什么）

本审计**没有**执行这些测试。

- Flutter：`test/` 下 19 个 `*_test.dart`。覆盖同意、书库样本、多语言阅读、整页翻译、缓存、锚点、方向、复习、词表、部分 UI。
- Android：`android/app/src/androidTest/.../NativePanelUiInstrumentation.kt` 与 `ParagraphAnnotationsTest.kt`。用假 `WindowManager` 断言滑动不打开卡片、旗标、洗色像素、hide/clear。没有设备滚动的断言。
- iOS：`ios/RunnerTests/RunnerTests.swift`、`ios/RunnerUITests/ReadingUITests.swift`（体积大，含 Vision 请求）。另有 `scripts/check_*.swift`。
- `54ffd35` 的 `verifyOverlayReadingRules()` 是纯函数检查，可在没有模拟器时编译运行。它不启动 ML Kit，也不把触摸交给另一个 App。

文档声称的真机记录（TestFlight 构建号、PiP 秒数、Fold5 菜单截图）留在 `docs/`。本审计不复述成新结论。

## 5. 双端资产、硬限制、最小闭环、不值得继续的路线

### 已有资产

两端共用：Flutter 书架与阅读 UI、TXT/EPUB/DOCX 抽文本、可选中 PDF 的选区翻译、考试词表、同意开关、DeepSeek 代理协议、段落缓存、简单复习阶梯。

Android 独有：MediaProjection、ML Kit、悬浮窗菜单/词卡/段落纸页、`54ffd35` 的隐形热区与行级洗色。

iOS 独有：Vision、分享扩展、ScreenCaptureKit、把译文画成 PiP 视频、Live Activity。这些在 `ca271a0` 就已经在，PR #1 没有改它们。

### 硬限制

1. 透明浮层不能既在 `ACTION_DOWN` 成为触摸目标，又被单测证明已经把同一次滑动交给底下的 App。当前代码拒绝做这个声称。
2. iOS 这条代码线做不到「贴在对方 App 原文坐标上的可点卡片」。
3. 没有文字层的 PDF/小说，原生菜单和选区 API 都够不着。
4. 默认分支 `main` 不是这套产品。合并目标若误选 `main`，会把 2.1.x 和 1.2.9 混成一次无法审的 diff。PR #1 的 base 现在是 `feat/screen-reading-redesign`，这是对的。

### 最小核心闭环（代码零件已经在，产品上还没收成一条明确入口）

给大学生读外文论文/教材，而不是做全 App 翻译器：

1. **能抽出文字**：继续用内阅读器。原文为主，卡住才翻译这一段或这一个词。这条路径最短，也不跟手势模型打架。
2. **抽不出文字**（扫描件、阅读器不给选区）：一次一页。系统截图、分享图片，或已经弹出的系统屏幕共享 → 本机 OCR → 语渡里的静态结果。不要在对方页面上留常驻标记。Android 的投影、iOS 的 `SCContentSharingPicker`、两边的图片 OCR 都是零件；仓库里没有一个名为「截一张图就结束」的已定产品流。这是半成品，不是未讨论的空想，也不是已交付功能。
3. 词汇收藏保持附属。离线只承诺英语词表和已经缓存的译文。

### 不值得继续加码的路线

- 再做一版贴满页边的 译/刻度/芯片。`e1ac674` 已经从这条退后，`54ffd35` 改成打开译文时才洗色。继续往「页面上的工具」加视觉，和「原文为主」相反。
- 把「滑动透传」当成还能靠旗标补完的工程。缺的是窗口模型，不是另一个 slop 常数。
- 用 Android 浮层规格要求 iOS PiP。PiP 是另一块屏幕上的视频。
- 把原生阅读菜单当成任意 PDF/小说 App 的总入口。菜单只存在于语渡已经开始的会话里。
- 在没有新的 ML Kit/Vision 截图证据时，把遮罩单测写成「OCR 已经不会读到自己」。

## 6. 关键文件

下列路径均相对于 `54ffd35e205e3e8fd7ad18e1310af13333487f1d`。iOS 与 `lib/` 同 `ca271a0`。

- `pubspec.yaml`：版本与依赖（epubx、syncfusion pdf、docx、image_picker）
- `lib/services/book_text_service.dart`：TXT/EPUB/DOCX
- `lib/screens/reading/pdf_reader_page.dart`：PDF 选区
- `lib/screens/scan/scan_reader_page.dart`：图片 OCR 阅读
- `lib/services/ai_translation_service.dart`：DeepSeek 请求
- `lib/services/ai_consent_store.dart`：数据流披露
- `lib/features/companion/screen_reader_bridge.dart`：平台通道
- `lib/features/companion/vocabulary_engine.dart`、`review_schedule.dart`
- `android/app/src/main/AndroidManifest.xml`
- `android/app/src/main/kotlin/com/wang/lingfer/MainActivity.kt`
- `android/app/src/main/kotlin/com/wang/lingfer/screen/ScreenReaderService.kt`
- `android/app/src/main/kotlin/com/wang/lingfer/screen/ParagraphAnnotations.kt`
- `android/app/src/main/kotlin/com/wang/lingfer/screen/OverlayReading.kt`
- `android/app/src/main/kotlin/com/wang/lingfer/screen/OcrPage.kt`
- `android/app/src/main/kotlin/com/wang/lingfer/screen/NativeOcrEngine.kt`
- `android/app/src/main/kotlin/com/wang/lingfer/screen/MultilingualTranslator.kt`
- `android/app/src/main/kotlin/com/wang/lingfer/screen/GlassAnnotations.kt`
- `ios/Runner/LiveScreenCapture.swift`
- `ios/Runner/VisionOcrPlugin.swift`
- `ios/Shared/NativeReadingModel.swift`
- `ios/LingferShare/ShareViewController.swift`
- `ios/LingferActivity/ReadingActivityWidget.swift`
- `ios/Runner/Info.plist`

链接前缀：`https://github.com/Wwang1119/lingfer/blob/54ffd35e205e3e8fd7ad18e1310af13333487f1d/`

## 7. 本审计没有做的事

- 没有跑测试，没有装到 Fold5 或 iPhone，没有打开 TestFlight。
- 没有把 `docs/` 里的通过记录重新验证。
- 没有读取或摘录真实代理 URL、App Secret、密钥库。
- 没有修改 PR #1。
