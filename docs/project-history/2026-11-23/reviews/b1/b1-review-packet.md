# B1 审查包

本包对应仓库 `Wwang1119/lingfer` 分支 `cursor/pdf-original-reading-plan-4662`。

- 契约提交：`9bf515f0d7f49c0e0aedd89c64a7eeafc97475b7`
- 实现提交：`9d42e38f4a6b6ec105909b97f7863ef5b48ea8e3`
- 基线：`origin/main` `3363596398d9c1fd89c8f6799f5af25b7cdf31ce`
- PR #1 head 仍是 `54ffd35e205e3e8fd7ad18e1310af13333487f1d`，redesign 仍是 `ca271a089845fe5ea849ebdbc6b6f06104692409`。这两条分支没有被修改或合并。
- 材料 PR：https://github.com/Wwang1119/lingfer/pull/2
- 本包不是设备结论，也不请求合并或发布。B1 停在这里，没有开始 B2。

## 锁定依赖

`pubspec.yaml` 约束仍是 `syncfusion_flutter_pdfviewer: ^33.1.44`。提交里的 `pubspec.lock` 没有改。直接依赖锁定为：

- 包名：`syncfusion_flutter_pdfviewer`
- 版本：`33.1.45`
- sha256：`278e83e9035a3e64896eded7be2c233d2b6be84541035318f1395fc87a713b5a`
- 锁定地址：`https://pub.flutter-io.cn`

本环境第一次 `flutter pub get` 没有指定镜像，解析器曾把该包解到 33.2.13。该结果已丢弃，锁文件已恢复，随后用 `PUB_HOSTED_URL=https://pub.flutter-io.cn` 重新取得 33.1.45。审查实现时以提交中的 lock 为准。

这次使用的工具链是临时安装的 Flutter 3.41.9（Dart 3.11.5，框架 revision `00b0c91f06`）。仓库没有把 Flutter 版本写进提交。

## 改动清单

契约提交只改 `docs/reviews/pdf-original-continuous-reading-phase-a.md`。

实现提交只新增：

- `lib/pdf_probe/pdf_text_norm.dart`
- `lib/pdf_probe/pdf_probe_models.dart`
- `lib/pdf_probe/pdf_locate.dart`
- `lib/pdf_probe/pdf_probe_session.dart`
- `lib/pdf_probe/pdf_restore.dart`
- `lib/pdf_probe/pdf_offline_probe_view.dart`
- `lib/pdf_probe/syncfusion_selection_snapshot.dart`
- `test/pdf_offline_probe_test.dart`
- `test/pdf_public_snapshot_test.dart`

没有修改 `PdfReaderPage`、书架、探索、Finder 打开、`ReadingScreen`、扫描页、`AiTranslationService`、`pubspec.yaml` 或 `pubspec.lock`。探针没有被这些入口引用。

## 实跑结果

工作目录 `/workspace`。`PATH` 前置 `/home/ubuntu/sdks/flutter/bin`。`PUB_HOSTED_URL=https://pub.flutter-io.cn`。

探针分析：

```text
flutter analyze lib/pdf_probe test/pdf_offline_probe_test.dart test/pdf_public_snapshot_test.dart
No issues found! (ran in 1.2s)
```

全库分析：

```text
flutter analyze
10 issues found，退出码 1
```

10 条都在未改动的 `lib/screens/reading/reading_screen.dart`（未使用声明、空比较、多余下划线）。B1 没有改这个文件，也没有把这些既有提示修掉。

测试：

```text
flutter test test/pdf_offline_probe_test.dart test/pdf_public_snapshot_test.dart
00:00 +13: All tests passed!
```

另一次既有首页测试：

```text
flutter test test/widget_test.dart
00:00 +1: All tests passed!
```

这 14 个测试都不创建 `SfPdfViewer`，不加载真实 PDF，不发网络请求。`selectionRestored` 只在一个单测里出现，输入的可见性、字形和遮挡都是测试写进去的布尔值，不是设备观察。

## 未执行

- 没有创建 `SfPdfViewer`，没有跑 pdfium 渲染，没有拖选真实或合成 PDF 页面。
- 没有 Android、Fold5、旋转、折叠或 iOS 真机。
- 没有冻结容差。`kProposedUncalibratedZoomDelta` 与 `kProposedUncalibratedScrollDelta` 不参与 `classifyRestore` 的通过判断。
- 没有 POST，没有同意存储，没有 AI 结果持久化。
- 没有跑付费模型。
- `snapshotPublicSelection` 只在单测里用手工构造的 `PdfTextLine` 调用。它证明适配器会打上 `publicCurrentPageGetter` 并立即复制行。它不证明真实控件在连续滚动下返回哪一页。

## 验收边界

公开 `getSelectedTextLines()` 只查控制器当前页。探针把这一来源标成 `publicCurrentPageGetter`，即使行页码等于当前页且文本相同，也判 `pageIdentityUnproven`，不提交锚点，不把回调文本显示成原句。

`externalFixture` 只由测试构造。无标签的 `null` 或空字符串不撤销已提交锚点。新的失败回调会撤下旧锚点和内存标注。离开时的 viewport 与选句时分开保存。恢复计划的 `initialPageNumber` 固定为 1，且不使用 `PageStorageKey`。几何变化或缺少可见性、字形、遮挡观察时，结果是 `unverified` 或 `failed`，不是 `selectionRestored`。

横向不相交的行框会被拒绝。这是保守的失败关闭，不是已验证的栏识别。正常换行因此被拒时，应计为误拒；B1 没有真实 PDF 误拒率。

合成数据只存在于测试代码的矩形和字符串里，没有上传用户 PDF，也不能代替真实 PDF 门禁。

联网、缓存、撤销和删书只写在契约 B1.6，代码里没有接线。存储归属将来是稳定书目 ID 加 H；`openSessionId` 不是永久键。撤销将来清除同意作用域内的 AI 结果和摘录并废止在途，保留纯阅读进度。这些都还没有实现。

## 契约 diff

下面是 `9bf515f0d7f49c0e0aedd89c64a7eeafc97475b7` 的完整补丁。

```diff
commit 9bf515f0d7f49c0e0aedd89c64a7eeafc97475b7
Author:     Cursor Agent <cursoragent@cursor.com>
AuthorDate: Mon Nov 23 12:09:44 2026 +0000
Commit:     Cursor Agent <cursoragent@cursor.com>
CommitDate: Mon Nov 23 12:09:44 2026 +0000

    docs: revise the PDF reading contract for offline B1
    
    Record the cross-review decisions that withdraw numeric restore as a pass, and freeze the narrower text comparison and future storage rules before any probe code.
    
    Co-authored-by: Wwang1119 <Wwang1119@users.noreply.github.com>

diff --git a/docs/reviews/pdf-original-continuous-reading-phase-a.md b/docs/reviews/pdf-original-continuous-reading-phase-a.md
index 5ff3a12..b321160 100644
--- a/docs/reviews/pdf-original-continuous-reading-phase-a.md
+++ b/docs/reviews/pdf-original-continuous-reading-phase-a.md
@@ -1,6 +1,133 @@
-# 语渡 PDF 原版连读原型 · 阶段 A 审查材料
+# 语渡 PDF 原版连读原型 · 阶段 A 证据与 B1 契约
 
-状态：只读调查与实现计划。本文件是给外部模型交叉审查的脱敏材料。阶段 A 没有修改业务代码，没有跑 Flutter 测试，没有设备结果，没有调用 DeepSeek，没有评论或合并 PR #1。
+状态：2026-11-23 第二次核对远端后，把三家阶段 A 交叉和协调方裁决收成 B1 契约。下文「B1 契约」与阶段 A 证据冲突时，以 B1 契约为准。阶段 A 里「读回 zoom/scroll 在容差内 + `addAnnotation` 不抛 + 短卡文本相同即回位成功」已经撤回。
+
+本修订仍不是设备结论，也不是发布结论。三家意见和裁决都不是已实测的平台事实。SDK 行为只引用阶段 A 读过的 33.1.45 公开包源码；未在本文件里把假说写成已复现故障。
+
+## B1 契约
+
+### B1.0 核对与取舍
+
+2026-11-23 再次 `git fetch`。`origin/main` 仍是 `3363596398d9c1fd89c8f6799f5af25b7cdf31ce`。本分支当时为 `06ae56066759ce6b970231ecf3ed0e5c84833ea5`，与 `origin/cursor/pdf-original-reading-plan-4662` 相同。PR #1 head 仍是 `54ffd35e205e3e8fd7ad18e1310af13333487f1d`，redesign 仍是 `ca271a089845fe5ea849ebdbc6b6f06104692409`。远端没有新的用户提交。PR #1 与 redesign 不合并、不修改。
+
+已读协调方裁决，以及 DeepSeek、Neon、GPT 三份官方交叉全文。一致且采纳的部分：基线留在 `main` 与 Syncfusion 33.1.45；不恢复原生拖选手柄；不把页码或同文当成回位；定位不确定就失败关闭并且零 POST；不退回裸 `selectedText`，不用重排代替；同意键独立于 `companion_ai_consent_*`；发送、上屏、实际提交三点都要再查；禁止按 `pdf_place_v1_` 前缀通删。
+
+三家有分歧、本契约按用户当轮指令冻结的部分：
+
+- 空白。裁决写「裁整串首尾空白（及首尾 LF）」，DeepSeek 交叉还把 NFC 放进白名单。「空白」可以理解成所有 Unicode 空白。这里冻结得更窄，作为比较上限：CRLF 与 CR 先统一成 LF；然后只裁整串首尾的 ASCII 空格（U+0020）和 LF（U+000A）。不裁 TAB、NBSP 或其他 Unicode 空白。不做 NFC，不吞内部空白，不改大小写、全半角、连字符或 `ﬁ/fi`。因此误拒只计次数，不靠放宽比较来减少。
+- 存储归属。裁决写「按书目/打开实例分键」。这里精确为：将来的持久记录归稳定书目 ID 加内容哈希 H。`openSessionId` 只用于当次打开里的投递和任务代际，不作为永久键，避免短命会话把记录留在库里。B1 不写这张表。
+- 撤销。不再留「隐藏或清除」二选一。将来的撤销是：废止该同意作用域内的在途 AI 结果，并清除该作用域内已存的 AI 结果和选区摘录；纯阅读进度保留。B1 不做持久化，所以这一条只约束以后的接线，本轮没有记录可删。
+
+### B1.1 本轮只做什么
+
+B1 是离线探针，不是产品替换。
+
+- 生产入口保持不动：书架、探索、Finder 打开、正文 `ReadingScreen`、扫描页仍走原来的页面。`PdfReaderPage` 仍是现有 PDF 入口。
+- 探针不发任何 HTTP，不调用 `AiTranslationService`，不把 AI 结果写入 `SharedPreferences` 或文件。
+- 短卡只显示离线状态。页身份未证明时，不把回调里的 `selectedText` 当成已定位原文展示。
+- 全量联网短卡、持久缓存、以及用联网短卡替换现有大面板，都要等 Android/Fold5 上锁定 33.1.45 的真实 PDF 离线首探，并且正式容差冻结之后。iOS 回归是以后声称「共享 PDF 改动安全」的门禁，不阻塞这次 Android 离线首探。这次 B1 也不做那次真机首探。
+- B1 结束后停住，不自动进入 B2。
+
+### B1.2 选区快照与页身份
+
+公开回调 `PdfTextSelectionChangedDetails` 只有 `selectedText` 和屏幕坐标 `globalSelectedRegion`，没有页码，也没有来源标签。`SfPdfViewerState.getSelectedTextLines()` 只读取 `controller.pageNumber` 对应的那一页画布。行上的 `pageNumber` 由该画布写成 `viewId + 1`。因此「行上的页码等于控制器当前页」是这次查询方式的结果，不是独立于控制器当前页的页证据。同文拼回相等同样不能证明没拿错页，也不能证明多栏顺序。
+
+探针在回调进入的同一同步调用里复制快照：回调文本、屏幕区域（只作临时几何，不作身份）、当时的行列表、以及当时读到的控制器页码。控制器页码只作为观察值保存。复制之后，后续防抖不得重新向 SDK 取行。SDK 没有标签说明这次 `null` 来自程序清选还是用户点空，禁止用自造的代际号把来源判成某一种。
+
+`null` 或空白回调不撤销已经提交的逻辑锚点，也不把未定位状态改成成功。它只把原生选区标成「已收到无标签清除信号」。
+
+新的一次非空回调如果不能提交锚点，则撤下旧卡和旧的内存标注，提示重选，不写有效锚点。这和上面的无标签 `null` 不同。
+
+提交锚点的必要条件，缺一则失败关闭：
+
+1. 行列表非空，每行文本非空。
+2. 每行页码是大于等于 1 的整数，且全部相同。
+3. 每个行框坐标有限，宽和高都大于 0。
+4. 若调用方提供了该页的页面尺寸，行框必须完全落在页面内。未提供页面尺寸时，不能证明行框在页内，失败关闭。
+5. 行框两两重叠，或两条行的横向区间不相交，都视为顺序无法由这个探针证明，失败关闭。探针不重排行序，也不把这条约定说成已验证的栏检测算法。
+6. 回调文本与按捕获顺序用 LF 拼接的行文本，在 B1.3 的规范化后逐码点相等。
+7. 页证据的种类不是「公开当前页取值器」。仅有该种类时，结果是 `pageIdentityUnproven`，失败关闭。禁止用控制器当前页加同文自证独立页身份。
+
+夹具测试可以带 `externalFixture` 页证据。那是测试自己写下的真值，不是 SDK 证明。生产适配代码不得制造这种证据。真实控件适配只允许标记 `publicCurrentPageGetter`。
+
+失败关闭的界面只给出状态，例如未能确认所在页、行框不足、文本不一致。零 POST。不展示未定位的 `selectedText` 作为原句。
+
+### B1.3 文本比较上限
+
+比较函数只做这两步，然后按码点比较：
+
+1. 把 CRLF 和单独的 CR 换成 LF。
+2. 只去掉整串开头和结尾连续的 U+0020 与 U+000A。
+
+行文本先按捕获顺序用 LF 拼成整串，再做上面两步。不逐行裁剪。因此第一行开头的 ASCII 空格属于整串开头，会被裁掉；最后一行结尾的 ASCII 空格和 LF 也一样。行与行之间的空格、行内空格、TAB、NBSP 都保留。
+
+下列差异必须保持不相等，测例要单独列出，不能被比较函数放行：`−5` 与 `5`，`10 m` 与 `10 mm`，`co-op` 与 `coop`，`ﬁ` 与 `fi`，NFC 组合形式与分解形式，内部多一个空格，开头或结尾的 NBSP。正常换行或合法断词若因此被拒，记为一次误拒，不把比较放宽。B1 没有真机误拒率，不设已经校准的停机阈值；预登记测例只证明比较函数会拒绝，不证明真实 PDF 的误拒率。
+
+### B1.4 逻辑锚点、清选与离开时视野
+
+逻辑锚点与原生选区是两套状态。锚点一旦提交，内容是文件哈希 H、1 基页、有序原行和页内行框。原生选区可以随后消失。
+
+内存标注是锚点的重放请求，不是原生选区。重放记录页和行框。同一次恢复只记录一次重放；新的失败定位或新锚点使旧重作废。无标签清除信号不删除重放记录。B1 不调用 `saveDocument`，不把标注写进用户文件。真实 `addAnnotation` 会清原生选区，这是阶段 A 读到的源码行为，不是本轮设备上复现的故障。探针用无标签 `null` 模拟这一后续信号，并要求锚点仍在。
+
+视野分两份：
+
+- 选句当时的 zoom 与 scroll 只作诊断，不用于恢复。
+- 离开时读取的 zoom、scrollX、scrollY，以及当时的视口宽高和方向，才是恢复输入。
+
+恢复计划只设置 `initialZoomLevel` 与 `initialScrollOffset`，`initialPageNumber` 保持 1。不使用 `PageStorageKey`。不调用 `jumpToPage`、`searchText` 或 `selectAnnotation` 来完成恢复。
+
+### B1.5 回位状态
+
+同几何下，`selectionRestored` 必须同时为真，缺一项就不是这个状态：
+
+1. 锚点指向当次手势的那一处：H、1 基页、有序原行、页内行框，且页证据不是当前页取值器自证。
+2. 那一处原句在离开时的视野里可见。
+3. 高亮逐行压在该处字形上。`addAnnotation` 不抛不能代替这一条。
+4. 默认短卡不遮挡原句。一键收起或改停靠位置只是补救，不能把遮挡判成通过。
+5. 离开时的 viewport 在之后稳定读回。读回比较的是离开时的值，不是选句时的值。
+
+只回到页码、只凭同文、只凭数值落在某个容差里、或原句不在视野、或标到另一处同文，都不得记成 `selectionRestored`。
+
+连续三帧只是一个未执行的候选采样方式。它不是通用通过标准。即便三帧数值相同，没有可判读的可见性、字形和遮挡证据，仍然不是 `selectionRestored`。
+
+临时容差如果出现在比较函数里，必须标成「拟议、未校准」。它只能让单测表达「数值接近」这一个必要但不足的观察，不能产生正式通过。正式容差和超时要等目标设备首轮校准之后、正式验收之前再冻结。B1 不冻结任何容差。
+
+几何变化（视口宽高或方向与离开时不同，包括旋转和折叠）时，禁止用旧偏移静默判 `selectionRestored`。结果是 `unverified`。可以另记「新视窗是否已定位」，但那不是原视野恢复。没有公开的 page-to-global 变换时，探针不自绘猜测框去宣称压住了字形。
+
+旋转页和非标准 CropBox 在真机未测之前标「不支持 / 未验证」，不因此取消未旋转文档以后单独做首探的可能。B1 本身不做该首探。
+
+### B1.6 以后的联网与缓存协议（B1 不接线）
+
+下面这些句子约束以后的实现，B1 的代码不得出现 POST、同意存储或 AI 结果磁盘记录。
+
+- 同意使用本分支自己的版本化键。不读写 `companion_ai_consent_*`，iOS 不把 `lingfer/share_reader` 当作 PDF 同意来源。未授权、已撤销、缺配置，都是零新 POST。关闭再开不补发。
+- 以后的界面要说明：只发送当次选中文字和当时另批写明的必要元数据；已经发出的数据不能从服务端撤回。B1 不发送，所以没有这条界面。必要数据的范围要另一次授权，不能在 B1 里扩大。
+- 身份分开存放：H、稳定书目 ID、`openSessionId`、锚点、选择代次、请求代次、同意代次。H 不是授权，也不是会话号。
+- 发送前、响应上屏前、缓存实际提交前，三点都重新检查：会话仍是这一次、请求代次仍是最新、锚点仍是当前、同意代次仍有效、卡片仍开、书未被删除且没有墓碑。检查与写入必须串行，或有等价的互斥。中间若撤销或删除，不得写入。A→B→A 的旧响应不得上屏或落盘。验收以后要专测「上屏后、写盘前撤权」。
+- 持久记录的归属键是稳定书目 ID 加 H。`openSessionId` 不进入这个键。同 H 的两本书目各写各的记录，响应也不跨书目投递。
+- 删除只移除该书目的引用和它名下的记录，并先写墓碑、废止在途写入，再精确删除。不按 `pdf_place_v1_` 前缀扫描。删一书不得清另一书。墓碑挡住的延迟写入不得复活。
+- 撤销递增同意代次，废止在途结果，并清除该同意作用域内的 PDF AI 结果和选区摘录。`progress_topChunk_` 与 `progress_page_` 这类纯阅读进度不删。B1 没有实现阅读进度，也没有实现这段清除。
+- 哈希不是加密。选区摘录和译解默认不进日志、崩溃报告或分析事件。损坏记录降级为未恢复。
+
+现有 `Book.stableKey` 是标题加难度，不能当作这里的稳定书目 ID。B1 不铸造持久书目 ID。
+
+### B1.7 仍是假说或未执行
+
+下列句子保持未验证。阶段 A 的源码阅读不能把它们升级成已复现：
+
+- 移动端延迟 `scaleTo` 与加载时 `jumpTo` 的先后和读回漂移。
+- 连续滚动时，当前页取值器是否会在邻页选区上返回另一页的同文行。
+- 多栏提取顺序、旋转页和高亮是否压住字形。
+- 正式容差、稳定读回超时、短卡高度、真实误拒率和遮挡率。
+- Linux、假控制器或单行合成夹具能否代表 Fold5 或 iOS。
+
+合成夹具如果出现在测试里，必须标明合成，不得写成真实 PDF 门禁。
+
+## 0. 阶段 A 当时的问题（通过定义已被 B1 取代）
+
+阶段 A 曾问审查者是否同意「读回 zoom/scroll 加内存标注加短卡同文」。三家交叉和裁决都不同意把这三项当成充分回位。该问句不再是契约。下面第 6 节的旧通过条件同样撤回，只保留为当时的提案记录。
+
+阶段 A 原文从这里继续。它记录的是 2026-11-23 早些时候的只读调查，不是 B1 的通过标准。
 
 核对时间：2026-11-23。远端以当次 `git fetch` 与 GitHub pulls API 为准，不沿用任务里的旧假设。
 
@@ -299,7 +426,9 @@ String _copiedTextLines(List<PdfTextLine> textLines) {
 
 视觉：继续用 PDF 页已有的 `#F6F4EE` 背景。短卡用内容高度和现有纸色卡片。`main` 没有打包中文字体；Android 会落到系统字体。中文是否舒服留给 Fold5 看，不在计划里宣称已经达标。不要从浮层分支搬字体或 46% 宽度规则。
 
-## 6. 可检验的回位契约
+## 6. 阶段 A 当时的回位提案（已撤回，不被 B1 使用）
+
+本节的通过条件已被文首 B1.5 取代。当时把「读回 zoom/scroll、标注调用不抛、短卡文本一致」写成通过，三家审查和裁决都认为这不够。下面原文保留，避免审查者看不到被撤回的句子。
 
 给定一份文件哈希为 H 的 PDF，离开时记录：
 
@@ -391,9 +520,11 @@ iOS 回归，防止共享 Dart 改坏已有实现：
 
 不要把“当前页查找”提前说成用户已经遇到的线上故障。当前应用根本没调用 `getSelectedTextLines()`。这是源码里的能力边界。
 
-## 9. 审查通过之后的实施清单
+## 9. 阶段 A 当时的实施清单（B1 不执行其中的联网与持久化）
+
+B1 只做文首契约允许的离线探针。下面的旧清单若要求替换 PDF 大面板、接入代理或写入 `pdf_place_v1_`，在真机首探和容差冻结之前不做。
 
-仍不要在阶段 A 做这些。审查意见汇入后，在同一分支继续：
+审查意见汇入后，在同一分支继续：
 
 1. 只加第 5 节的纯 Dart 类型、PDF 页装配和对应 `flutter test`。不改浮层分支。
 2. PDF 页：`GlobalKey<SfPdfViewerState>`；加载后按第 6 节恢复；选区经 `PdfLocatedSelection`；短卡替换该页的 `AppleGlassPanel`。
```

## 实现 diff

下面是 `9bf515f0d7f49c0e0aedd89c64a7eeafc97475b7..9d42e38f4a6b6ec105909b97f7863ef5b48ea8e3` 的完整补丁。新增文件的正文都在这个补丁里。

```diff
diff --git a/lib/pdf_probe/pdf_locate.dart b/lib/pdf_probe/pdf_locate.dart
new file mode 100644
index 0000000..287cd08
--- /dev/null
+++ b/lib/pdf_probe/pdf_locate.dart
@@ -0,0 +1,99 @@
+import 'dart:ui';
+
+import 'pdf_probe_models.dart';
+import 'pdf_text_norm.dart';
+
+LocateDecision locateSelection(PdfSelectionSnapshot snapshot) {
+  final lines = snapshot.lines;
+  if (lines.isEmpty) return const LocateRejected(LocateFailure.noLines);
+  if (lines.any((line) => line.text.isEmpty)) {
+    return const LocateRejected(LocateFailure.emptyLineText);
+  }
+  if (lines.any((line) => line.pageNumber < 1)) {
+    return const LocateRejected(LocateFailure.invalidPage);
+  }
+  final page = lines.first.pageNumber;
+  if (lines.any((line) => line.pageNumber != page)) {
+    return const LocateRejected(LocateFailure.crossPage);
+  }
+  if (lines.any((line) => !_finitePositive(line.bounds))) {
+    return const LocateRejected(LocateFailure.badBounds);
+  }
+  if (lines.any((line) => line.pageSize == null)) {
+    return const LocateRejected(LocateFailure.pageSizeUnavailable);
+  }
+  if (lines.any((line) => !_insidePage(line.bounds, line.pageSize!))) {
+    return const LocateRejected(LocateFailure.boundsOutsidePage);
+  }
+  if (_orderUnproven(lines)) {
+    return const LocateRejected(LocateFailure.orderAmbiguous);
+  }
+  final callback = snapshot.selectedText;
+  if (callback == null ||
+      !selectionTextsEqual(callback, lines.map((line) => line.text))) {
+    return const LocateRejected(LocateFailure.textMismatch);
+  }
+  if (snapshot.evidence != PageEvidenceKind.externalFixture) {
+    return const LocateRejected(LocateFailure.pageIdentityUnproven);
+  }
+  final hash = snapshot.fileHash;
+  if (hash == null || hash.isEmpty) {
+    return const LocateRejected(LocateFailure.fileHashMissing);
+  }
+  return LocateCommitted(
+    PdfAnchor(
+      fileHash: hash,
+      pageNumber: page,
+      lines: List<PdfLineSnapshot>.unmodifiable(lines),
+    ),
+  );
+}
+
+bool _finitePositive(Rect bounds) {
+  return bounds.left.isFinite &&
+      bounds.top.isFinite &&
+      bounds.right.isFinite &&
+      bounds.bottom.isFinite &&
+      bounds.width > 0 &&
+      bounds.height > 0;
+}
+
+bool _insidePage(Rect bounds, Size pageSize) {
+  if (!(pageSize.width > 0) || !(pageSize.height > 0)) return false;
+  return bounds.left >= 0 &&
+      bounds.top >= 0 &&
+      bounds.right <= pageSize.width &&
+      bounds.bottom <= pageSize.height;
+}
+
+/// Overlapping boxes, or horizontally disjoint boxes, do not have a reading
+/// order this probe can prove. The check does not reorder lines and is not a
+/// column detector.
+bool _orderUnproven(List<PdfLineSnapshot> lines) {
+  for (var i = 0; i < lines.length; i += 1) {
+    for (var j = i + 1; j < lines.length; j += 1) {
+      final a = lines[i].bounds;
+      final b = lines[j].bounds;
+      if (_positiveIntersection(a, b) || _horizontallyDisjoint(a, b)) {
+        return true;
+      }
+    }
+  }
+  return false;
+}
+
+bool _positiveIntersection(Rect a, Rect b) {
+  final width = _overlap(a.left, a.right, b.left, b.right);
+  final height = _overlap(a.top, a.bottom, b.top, b.bottom);
+  return width > 0 && height > 0;
+}
+
+double _overlap(double a0, double a1, double b0, double b1) {
+  final start = a0 > b0 ? a0 : b0;
+  final end = a1 < b1 ? a1 : b1;
+  return end - start;
+}
+
+bool _horizontallyDisjoint(Rect a, Rect b) {
+  return a.right <= b.left || b.right <= a.left;
+}
diff --git a/lib/pdf_probe/pdf_offline_probe_view.dart b/lib/pdf_probe/pdf_offline_probe_view.dart
new file mode 100644
index 0000000..51be448
--- /dev/null
+++ b/lib/pdf_probe/pdf_offline_probe_view.dart
@@ -0,0 +1,131 @@
+import 'package:flutter/material.dart';
+
+import 'pdf_probe_models.dart';
+import 'pdf_probe_session.dart';
+
+String locateFailureLabel(LocateFailure failure) {
+  return switch (failure) {
+    LocateFailure.noLines => '没有可定位的行',
+    LocateFailure.emptyLineText => '有空行，已失败关闭',
+    LocateFailure.invalidPage => '页码无效，已失败关闭',
+    LocateFailure.crossPage => '选区跨页，已失败关闭',
+    LocateFailure.badBounds => '行框无效，已失败关闭',
+    LocateFailure.pageSizeUnavailable => '没有页面尺寸，已失败关闭',
+    LocateFailure.boundsOutsidePage => '行框超出页面，已失败关闭',
+    LocateFailure.orderAmbiguous => '行序无法证明，已失败关闭',
+    LocateFailure.textMismatch => '文本与行不一致，已失败关闭',
+    LocateFailure.fileHashMissing => '没有文件身份，已失败关闭',
+    LocateFailure.pageIdentityUnproven => '未能确认选区所在页',
+  };
+}
+
+String restoreVerdictLabel(RestoreVerdict verdict) {
+  return switch (verdict) {
+    RestoreVerdict.selectionRestored => '原句已恢复',
+    RestoreVerdict.unverified => '回位未验证',
+    RestoreVerdict.failed => '回位失败',
+  };
+}
+
+/// Offline probe surface. It is not registered from the shelf, catalog,
+/// Finder import, text reader, or scan reader.
+class PdfOfflineProbeView extends StatelessWidget {
+  const PdfOfflineProbeView({
+    super.key,
+    required this.session,
+    required this.readViewport,
+  });
+
+  final PdfProbeSession session;
+  final PdfViewport Function() readViewport;
+
+  @override
+  Widget build(BuildContext context) {
+    return AnimatedBuilder(
+      animation: session,
+      builder: (context, _) {
+        final decision = session.decision;
+        final anchor = session.anchor;
+        final leave = session.leaveRecord;
+        final verdict = session.reopenVerdict;
+        return Material(
+          color: const Color(0xFFF6F4EE),
+          child: Column(
+            crossAxisAlignment: CrossAxisAlignment.stretch,
+            children: [
+              const SizedBox(
+                key: Key('pdf-probe-page-slot'),
+                height: 180,
+                child: ColoredBox(color: Color(0xFFE7E1D6)),
+              ),
+              Padding(
+                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
+                child: DecoratedBox(
+                  key: const Key('pdf-probe-card'),
+                  decoration: BoxDecoration(
+                    color: const Color(0xFFFFFCF8),
+                    borderRadius: BorderRadius.circular(12),
+                    border: Border.all(color: const Color(0x14000000)),
+                  ),
+                  child: Padding(
+                    padding: const EdgeInsets.all(12),
+                    child: Column(
+                      crossAxisAlignment: CrossAxisAlignment.start,
+                      children: [
+                        const Text('离线占位，未请求模型'),
+                        const SizedBox(height: 8),
+                        Text(
+                          decision is LocateRejected
+                              ? locateFailureLabel(decision.failure)
+                              : (anchor == null ? '尚未提交锚点' : '锚点已由夹具页证据提交'),
+                          key: const Key('pdf-probe-status'),
+                        ),
+                        if (anchor != null) ...[
+                          const SizedBox(height: 8),
+                          for (var i = 0; i < anchor.lines.length; i += 1)
+                            Text(
+                              anchor.lines[i].text,
+                              key: Key('pdf-probe-line-$i'),
+                            ),
+                        ],
+                        if (session.annotation != null) ...[
+                          const SizedBox(height: 8),
+                          Text(
+                            '内存标注已记录，尚未验证是否压住字形',
+                            key: const Key('pdf-probe-annotation'),
+                          ),
+                        ],
+                        if (session.nativeCleared)
+                          const Text('已收到无标签清除信号，锚点未因此撤销'),
+                        if (leave != null) ...[
+                          const SizedBox(height: 8),
+                          Text(
+                            '离开时 zoom ${leave.viewport.zoom} '
+                            'x ${leave.viewport.scrollX} '
+                            'y ${leave.viewport.scrollY}',
+                            key: const Key('pdf-probe-leave-viewport'),
+                          ),
+                        ],
+                        if (verdict != null)
+                          Text(
+                            restoreVerdictLabel(verdict),
+                            key: const Key('pdf-probe-verdict'),
+                          ),
+                        const SizedBox(height: 8),
+                        TextButton(
+                          key: const Key('pdf-probe-leave'),
+                          onPressed: () => session.leave(readViewport()),
+                          child: const Text('记录离开时视野'),
+                        ),
+                      ],
+                    ),
+                  ),
+                ),
+              ),
+            ],
+          ),
+        );
+      },
+    );
+  }
+}
diff --git a/lib/pdf_probe/pdf_probe_models.dart b/lib/pdf_probe/pdf_probe_models.dart
new file mode 100644
index 0000000..c1d414c
--- /dev/null
+++ b/lib/pdf_probe/pdf_probe_models.dart
@@ -0,0 +1,218 @@
+import 'dart:ui';
+
+/// Where a page number on a captured line came from.
+///
+/// [publicCurrentPageGetter] is the public `getSelectedTextLines` result.
+/// That getter reads the canvas of `controller.pageNumber`, so a matching
+/// page number is not independent proof of the gesture's page.
+/// [externalFixture] is written by a test as its own ground truth. The
+/// Syncfusion adapter is not allowed to produce it.
+enum PageEvidenceKind { publicCurrentPageGetter, externalFixture }
+
+enum PdfOrientation { portrait, landscape }
+
+class PdfViewport {
+  const PdfViewport({
+    required this.zoom,
+    required this.scrollX,
+    required this.scrollY,
+    required this.width,
+    required this.height,
+    required this.orientation,
+  });
+
+  final double zoom;
+  final double scrollX;
+  final double scrollY;
+  final double width;
+  final double height;
+  final PdfOrientation orientation;
+
+  static const identity = PdfViewport(
+    zoom: 1,
+    scrollX: 0,
+    scrollY: 0,
+    width: 400,
+    height: 800,
+    orientation: PdfOrientation.portrait,
+  );
+}
+
+class PdfLineSnapshot {
+  const PdfLineSnapshot({
+    required this.pageNumber,
+    required this.text,
+    required this.bounds,
+    required this.pageSize,
+  });
+
+  final int pageNumber;
+  final String text;
+  final Rect bounds;
+  final Size? pageSize;
+}
+
+class PdfSelectionSnapshot {
+  const PdfSelectionSnapshot({
+    required this.selectedText,
+    required this.globalSelectedRegion,
+    required this.controllerPageNumber,
+    required this.lines,
+    required this.evidence,
+    required this.fileHash,
+  });
+
+  final String? selectedText;
+  final Rect? globalSelectedRegion;
+  final int? controllerPageNumber;
+  final List<PdfLineSnapshot> lines;
+  final PageEvidenceKind evidence;
+  final String? fileHash;
+
+  bool get isUntaggedClear => selectedText == null || selectedText!.isEmpty;
+
+  PdfSelectionSnapshot copy() {
+    return PdfSelectionSnapshot(
+      selectedText: selectedText,
+      globalSelectedRegion: globalSelectedRegion,
+      controllerPageNumber: controllerPageNumber,
+      lines: List<PdfLineSnapshot>.unmodifiable(lines),
+      evidence: evidence,
+      fileHash: fileHash,
+    );
+  }
+}
+
+enum LocateFailure {
+  noLines,
+  emptyLineText,
+  invalidPage,
+  crossPage,
+  badBounds,
+  pageSizeUnavailable,
+  boundsOutsidePage,
+  orderAmbiguous,
+  textMismatch,
+  fileHashMissing,
+  pageIdentityUnproven,
+}
+
+class PdfAnchor {
+  const PdfAnchor({
+    required this.fileHash,
+    required this.pageNumber,
+    required this.lines,
+  });
+
+  final String fileHash;
+  final int pageNumber;
+  final List<PdfLineSnapshot> lines;
+}
+
+class MemoryAnnotation {
+  const MemoryAnnotation({
+    required this.generation,
+    required this.pageNumber,
+    required this.lineBounds,
+  });
+
+  final int generation;
+  final int pageNumber;
+  final List<Rect> lineBounds;
+}
+
+sealed class LocateDecision {
+  const LocateDecision();
+}
+
+class LocateRejected extends LocateDecision {
+  const LocateRejected(this.failure);
+
+  final LocateFailure failure;
+}
+
+class LocateCommitted extends LocateDecision {
+  const LocateCommitted(this.anchor);
+
+  final PdfAnchor anchor;
+}
+
+class PdfRestorePlan {
+  const PdfRestorePlan({
+    required this.initialZoomLevel,
+    required this.initialScrollX,
+    required this.initialScrollY,
+    required this.initialPageNumber,
+    required this.usePageStorageKey,
+  });
+
+  final double initialZoomLevel;
+  final double initialScrollX;
+  final double initialScrollY;
+  final int initialPageNumber;
+  final bool usePageStorageKey;
+}
+
+class PdfLeaveRecord {
+  const PdfLeaveRecord({
+    required this.viewport,
+    required this.anchor,
+    required this.annotation,
+    required this.failure,
+  });
+
+  final PdfViewport viewport;
+  final PdfAnchor? anchor;
+  final MemoryAnnotation? annotation;
+  final LocateFailure? failure;
+}
+
+/// Observations supplied by a caller. Null visual fields mean they were not
+/// observed. This probe never fills them from a device.
+class ReadbackObservation {
+  const ReadbackObservation({
+    required this.zoom,
+    required this.scrollX,
+    required this.scrollY,
+    required this.width,
+    required this.height,
+    required this.orientation,
+    required this.sentenceVisible,
+    required this.highlightOnGlyphs,
+    required this.cardOccludesSentence,
+    required this.stableFrameCount,
+  });
+
+  final double zoom;
+  final double scrollX;
+  final double scrollY;
+  final double width;
+  final double height;
+  final PdfOrientation orientation;
+  final bool? sentenceVisible;
+  final bool? highlightOnGlyphs;
+  final bool? cardOccludesSentence;
+  final int stableFrameCount;
+
+  factory ReadbackObservation.unknownMatchingGeometry(PdfLeaveRecord record) {
+    final viewport = record.viewport;
+    return ReadbackObservation(
+      zoom: viewport.zoom,
+      scrollX: viewport.scrollX,
+      scrollY: viewport.scrollY,
+      width: viewport.width,
+      height: viewport.height,
+      orientation: viewport.orientation,
+      sentenceVisible: null,
+      highlightOnGlyphs: null,
+      cardOccludesSentence: null,
+      stableFrameCount: 0,
+    );
+  }
+}
+
+enum RestoreVerdict { selectionRestored, unverified, failed }
+
+/// Proposed only. [classifyRestore] does not treat these deltas as a pass.
+const double kProposedUncalibratedZoomDelta = 0.01;
+const double kProposedUncalibratedScrollDelta = 1.0;
diff --git a/lib/pdf_probe/pdf_probe_session.dart b/lib/pdf_probe/pdf_probe_session.dart
new file mode 100644
index 0000000..04e6530
--- /dev/null
+++ b/lib/pdf_probe/pdf_probe_session.dart
@@ -0,0 +1,99 @@
+import 'package:flutter/foundation.dart';
+
+import 'pdf_locate.dart';
+import 'pdf_probe_models.dart';
+import 'pdf_restore.dart';
+
+/// Offline selection session.
+///
+/// An untagged null callback does not say whether the SDK or the user cleared
+/// the native selection. It never removes a committed anchor. A later non-empty
+/// callback is a new attempt and can replace that anchor when it fails.
+class PdfProbeSession extends ChangeNotifier {
+  PdfSelectionSnapshot? frozenSnapshot;
+  int snapshotSeq = 0;
+  int _appliedSeq = 0;
+  int _annotationGeneration = 0;
+  int annotationApplications = 0;
+
+  LocateDecision? decision;
+  PdfAnchor? anchor;
+  MemoryAnnotation? annotation;
+  bool nativeCleared = false;
+  PdfViewport? viewportAtSelection;
+  PdfLeaveRecord? leaveRecord;
+  RestoreVerdict? reopenVerdict;
+
+  static const int outboundRequestCount = 0;
+
+  void onCallback(
+    PdfSelectionSnapshot incoming, {
+    required PdfViewport viewportNow,
+  }) {
+    if (incoming.isUntaggedClear) {
+      nativeCleared = true;
+      notifyListeners();
+      return;
+    }
+    snapshotSeq += 1;
+    frozenSnapshot = incoming.copy();
+    viewportAtSelection = viewportNow;
+    nativeCleared = false;
+    notifyListeners();
+  }
+
+  void applyPending() {
+    final snapshot = frozenSnapshot;
+    if (snapshot == null || snapshot.isUntaggedClear) return;
+    if (_appliedSeq == snapshotSeq) return;
+    _appliedSeq = snapshotSeq;
+    final next = locateSelection(snapshot);
+    decision = next;
+    if (next is LocateCommitted) {
+      anchor = next.anchor;
+      _annotationGeneration += 1;
+      annotation = MemoryAnnotation(
+        generation: _annotationGeneration,
+        pageNumber: next.anchor.pageNumber,
+        lineBounds: List.unmodifiable(
+          next.anchor.lines.map((line) => line.bounds),
+        ),
+      );
+      annotationApplications = 1;
+    } else {
+      anchor = null;
+      annotation = null;
+      annotationApplications = 0;
+    }
+    notifyListeners();
+  }
+
+  PdfLeaveRecord leave(PdfViewport viewportNow) {
+    final current = decision;
+    final record = PdfLeaveRecord(
+      viewport: viewportNow,
+      anchor: anchor,
+      annotation: annotation,
+      failure: current is LocateRejected ? current.failure : null,
+    );
+    leaveRecord = record;
+    notifyListeners();
+    return record;
+  }
+
+  /// In-memory reopen. [observation] defaults to unknown visuals, so the
+  /// verdict stays unverified. The annotation is counted once.
+  void reopen(PdfLeaveRecord record, {ReadbackObservation? observation}) {
+    final seen =
+        observation ?? ReadbackObservation.unknownMatchingGeometry(record);
+    reopenVerdict = classifyRestore(record, seen);
+    leaveRecord = record;
+    anchor = record.anchor;
+    annotation = record.annotation;
+    decision = record.failure == null
+        ? (record.anchor == null ? null : LocateCommitted(record.anchor!))
+        : LocateRejected(record.failure!);
+    annotationApplications = record.annotation == null ? 0 : 1;
+    notifyListeners();
+  }
+}
diff --git a/lib/pdf_probe/pdf_restore.dart b/lib/pdf_probe/pdf_restore.dart
new file mode 100644
index 0000000..a4db458
--- /dev/null
+++ b/lib/pdf_probe/pdf_restore.dart
@@ -0,0 +1,62 @@
+import 'pdf_probe_models.dart';
+
+PdfRestorePlan planRestore(PdfLeaveRecord record) {
+  return PdfRestorePlan(
+    initialZoomLevel: record.viewport.zoom,
+    initialScrollX: record.viewport.scrollX,
+    initialScrollY: record.viewport.scrollY,
+    initialPageNumber: 1,
+    usePageStorageKey: false,
+  );
+}
+
+bool withinProposedUncalibratedTolerance({
+  required PdfViewport leave,
+  required ReadbackObservation observation,
+}) {
+  final zoomGap = (observation.zoom - leave.zoom).abs();
+  final xGap = (observation.scrollX - leave.scrollX).abs();
+  final yGap = (observation.scrollY - leave.scrollY).abs();
+  return zoomGap <= kProposedUncalibratedZoomDelta &&
+      xGap <= kProposedUncalibratedScrollDelta &&
+      yGap <= kProposedUncalibratedScrollDelta;
+}
+
+bool geometryChanged(PdfViewport leave, ReadbackObservation observation) {
+  return observation.width != leave.width ||
+      observation.height != leave.height ||
+      observation.orientation != leave.orientation;
+}
+
+bool _numbersMatchLeave(PdfViewport leave, ReadbackObservation observation) {
+  return observation.zoom == leave.zoom &&
+      observation.scrollX == leave.scrollX &&
+      observation.scrollY == leave.scrollY;
+}
+
+/// Three stable frames are ignored on purpose. A numeric match is not a pass.
+RestoreVerdict classifyRestore(
+  PdfLeaveRecord record,
+  ReadbackObservation observation,
+) {
+  if (geometryChanged(record.viewport, observation)) {
+    return RestoreVerdict.unverified;
+  }
+  final sentence = observation.sentenceVisible;
+  final glyphs = observation.highlightOnGlyphs;
+  final occludes = observation.cardOccludesSentence;
+  if (sentence == null || glyphs == null || occludes == null) {
+    return RestoreVerdict.unverified;
+  }
+  final numbersMatch = _numbersMatchLeave(record.viewport, observation);
+  final anchor = record.anchor;
+  if (numbersMatch &&
+      sentence &&
+      glyphs &&
+      !occludes &&
+      anchor != null &&
+      anchor.lines.isNotEmpty) {
+    return RestoreVerdict.selectionRestored;
+  }
+  return RestoreVerdict.failed;
+}
diff --git a/lib/pdf_probe/pdf_text_norm.dart b/lib/pdf_probe/pdf_text_norm.dart
new file mode 100644
index 0000000..0725e6c
--- /dev/null
+++ b/lib/pdf_probe/pdf_text_norm.dart
@@ -0,0 +1,41 @@
+/// Selection text comparison for the offline probe.
+///
+/// The whole string is normalized in two steps only: CR and CRLF become LF,
+/// then only leading and trailing U+0020 and U+000A are removed. This is an
+/// upper bound. It does not trim other Unicode whitespace, apply NFC, or
+/// collapse spaces inside the string.
+library;
+
+String unifyNewlines(String value) {
+  return value.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
+}
+
+String trimAsciiSpaceAndLineFeed(String value) {
+  var start = 0;
+  var end = value.length;
+  while (start < end) {
+    final unit = value.codeUnitAt(start);
+    if (unit != 0x20 && unit != 0x0A) break;
+    start += 1;
+  }
+  while (end > start) {
+    final unit = value.codeUnitAt(end - 1);
+    if (unit != 0x20 && unit != 0x0A) break;
+    end -= 1;
+  }
+  return value.substring(start, end);
+}
+
+String normalizeSelectionText(String value) {
+  return trimAsciiSpaceAndLineFeed(unifyNewlines(value));
+}
+
+String joinCapturedLines(Iterable<String> lines) {
+  return lines.join('\n');
+}
+
+bool selectionTextsEqual(String callbackText, Iterable<String> lineTexts) {
+  final left = normalizeSelectionText(callbackText);
+  final right = normalizeSelectionText(joinCapturedLines(lineTexts));
+  return left == right;
+}
diff --git a/lib/pdf_probe/syncfusion_selection_snapshot.dart b/lib/pdf_probe/syncfusion_selection_snapshot.dart
new file mode 100644
index 0000000..acc0151
--- /dev/null
+++ b/lib/pdf_probe/syncfusion_selection_snapshot.dart
@@ -0,0 +1,38 @@
+import 'dart:ui';
+
+import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';
+
+import 'pdf_probe_models.dart';
+
+/// Copies a Syncfusion callback into a probe snapshot at the moment of the call.
+///
+/// The closures are invoked synchronously, before this function returns. The
+/// evidence kind is always [PageEvidenceKind.publicCurrentPageGetter]. The
+/// production PDF page does not call this function.
+PdfSelectionSnapshot snapshotPublicSelection({
+  required String? selectedText,
+  required Rect? globalSelectedRegion,
+  required int Function() readControllerPageNumber,
+  required List<PdfTextLine> Function() readLinesNow,
+  required Map<int, Size> pageSizesByReportedPage,
+  String? fileHash,
+}) {
+  final controllerPageNumber = readControllerPageNumber();
+  final lines = List<PdfTextLine>.of(readLinesNow());
+  return PdfSelectionSnapshot(
+    selectedText: selectedText,
+    globalSelectedRegion: globalSelectedRegion,
+    controllerPageNumber: controllerPageNumber,
+    fileHash: fileHash,
+    evidence: PageEvidenceKind.publicCurrentPageGetter,
+    lines: List<PdfLineSnapshot>.unmodifiable([
+      for (final line in lines)
+        PdfLineSnapshot(
+          pageNumber: line.pageNumber,
+          text: line.text,
+          bounds: line.bounds,
+          pageSize: pageSizesByReportedPage[line.pageNumber],
+        ),
+    ]),
+  );
+}
diff --git a/test/pdf_offline_probe_test.dart b/test/pdf_offline_probe_test.dart
new file mode 100644
index 0000000..85fcece
--- /dev/null
+++ b/test/pdf_offline_probe_test.dart
@@ -0,0 +1,479 @@
+import 'package:flutter/material.dart';
+import 'package:flutter_test/flutter_test.dart';
+import 'package:lingfer/pdf_probe/pdf_locate.dart';
+import 'package:lingfer/pdf_probe/pdf_offline_probe_view.dart';
+import 'package:lingfer/pdf_probe/pdf_probe_models.dart';
+import 'package:lingfer/pdf_probe/pdf_probe_session.dart';
+import 'package:lingfer/pdf_probe/pdf_restore.dart';
+import 'package:lingfer/pdf_probe/pdf_text_norm.dart';
+
+const _page = Size(200, 400);
+
+PdfLineSnapshot _line(
+  String text,
+  Rect bounds, {
+  int page = 2,
+  Size? pageSize = _page,
+}) {
+  return PdfLineSnapshot(
+    pageNumber: page,
+    text: text,
+    bounds: bounds,
+    pageSize: pageSize,
+  );
+}
+
+PdfSelectionSnapshot _snapshot({
+  required String? text,
+  required List<PdfLineSnapshot> lines,
+  PageEvidenceKind evidence = PageEvidenceKind.externalFixture,
+  int controllerPageNumber = 1,
+  String? fileHash = 'hash-h',
+}) {
+  return PdfSelectionSnapshot(
+    selectedText: text,
+    globalSelectedRegion: const Rect.fromLTWH(0, 0, 10, 10),
+    controllerPageNumber: controllerPageNumber,
+    lines: lines,
+    evidence: evidence,
+    fileHash: fileHash,
+  );
+}
+
+PdfSelectionSnapshot _singleColumn({
+  required String text,
+  PageEvidenceKind evidence = PageEvidenceKind.externalFixture,
+  int linePage = 2,
+  int controllerPage = 1,
+}) {
+  final parts = text.split('\n');
+  return _snapshot(
+    text: text,
+    evidence: evidence,
+    controllerPageNumber: controllerPage,
+    lines: [
+      for (var i = 0; i < parts.length; i += 1)
+        _line(
+          parts[i],
+          Rect.fromLTWH(10, 20.0 + (i * 24), 120, 12),
+          page: linePage,
+        ),
+    ],
+  );
+}
+
+void main() {
+  group('text comparison upper bound', () {
+    test('unifies newlines and trims only whole-string ASCII space and LF', () {
+      expect(
+        selectionTextsEqual('  Hello\r\nworld  \n', const ['Hello', 'world']),
+        isTrue,
+      );
+      expect(selectionTextsEqual('Hello', const ['Hello']), isTrue);
+    });
+
+    test('does not treat other differences as equal', () {
+      final ledger = <String>[];
+      void reject(String id, String callback, List<String> lines) {
+        expect(selectionTextsEqual(callback, lines), isFalse, reason: id);
+        ledger.add(id);
+      }
+
+      reject('unicode-minus', '−5', const ['5']);
+      reject('unit-space', '10 m', const ['10 mm']);
+      reject('hyphen-word', 'co-op', const ['coop']);
+      reject('ligature', 'ﬁ', const ['fi']);
+      reject('nfc', 'e\u0301', const ['é']);
+      reject('internal-space', '10  m', const ['10 m']);
+      reject('leading-nbsp', '\u00A0Hello', const ['Hello']);
+      reject('trailing-nbsp', 'Hello\u00A0', const ['Hello']);
+      reject('leading-tab', '\tHello', const ['Hello']);
+      expect(ledger, [
+        'unicode-minus',
+        'unit-space',
+        'hyphen-word',
+        'ligature',
+        'nfc',
+        'internal-space',
+        'leading-nbsp',
+        'trailing-nbsp',
+        'leading-tab',
+      ]);
+    });
+  });
+
+  group('locate', () {
+    test('current page plus identical text is not an independent page', () {
+      final snapshot = _singleColumn(
+        text: 'Same sentence',
+        evidence: PageEvidenceKind.publicCurrentPageGetter,
+        linePage: 1,
+        controllerPage: 1,
+      );
+      expect(snapshot.lines.single.pageNumber, snapshot.controllerPageNumber);
+      expect(
+        selectionTextsEqual(
+          snapshot.selectedText!,
+          snapshot.lines.map((line) => line.text),
+        ),
+        isTrue,
+      );
+      final decision = locateSelection(snapshot);
+      expect(decision, isA<LocateRejected>());
+      expect(
+        (decision as LocateRejected).failure,
+        LocateFailure.pageIdentityUnproven,
+      );
+    });
+
+    test(
+      'empty lines, bad bounds, cross page, and column-like boxes fail closed',
+      () {
+        expect(
+          (locateSelection(_snapshot(text: 'A', lines: const []))
+                  as LocateRejected)
+              .failure,
+          LocateFailure.noLines,
+        );
+        expect(
+          (locateSelection(
+                    _snapshot(
+                      text: 'A',
+                      lines: [_line('', const Rect.fromLTWH(10, 20, 40, 12))],
+                    ),
+                  )
+                  as LocateRejected)
+              .failure,
+          LocateFailure.emptyLineText,
+        );
+        expect(
+          (locateSelection(
+                    _snapshot(
+                      text: 'A',
+                      lines: [_line('A', const Rect.fromLTWH(10, 20, 0, 12))],
+                    ),
+                  )
+                  as LocateRejected)
+              .failure,
+          LocateFailure.badBounds,
+        );
+        expect(
+          (locateSelection(
+                    _snapshot(
+                      text: 'A\nB',
+                      lines: [
+                        _line(
+                          'A',
+                          const Rect.fromLTWH(10, 20, 40, 12),
+                          page: 1,
+                        ),
+                        _line(
+                          'B',
+                          const Rect.fromLTWH(10, 40, 40, 12),
+                          page: 2,
+                        ),
+                      ],
+                    ),
+                  )
+                  as LocateRejected)
+              .failure,
+          LocateFailure.crossPage,
+        );
+        expect(
+          (locateSelection(
+                    _snapshot(
+                      text: 'Left\nRight',
+                      lines: [
+                        _line('Left', const Rect.fromLTWH(10, 20, 40, 12)),
+                        _line('Right', const Rect.fromLTWH(120, 20, 40, 12)),
+                      ],
+                    ),
+                  )
+                  as LocateRejected)
+              .failure,
+          LocateFailure.orderAmbiguous,
+        );
+      },
+    );
+
+    test('a fixture page can commit when geometry and text agree', () {
+      final decision = locateSelection(_singleColumn(text: 'Second sentence'));
+      expect(decision, isA<LocateCommitted>());
+      final anchor = (decision as LocateCommitted).anchor;
+      expect(anchor.pageNumber, 2);
+      expect(anchor.fileHash, 'hash-h');
+      expect(anchor.lines.single.text, 'Second sentence');
+    });
+  });
+
+  group('session stand-in, not a Syncfusion controller', () {
+    late PdfProbeSession session;
+    var viewport = const PdfViewport(
+      zoom: 1,
+      scrollX: 0,
+      scrollY: 0,
+      width: 400,
+      height: 800,
+      orientation: PdfOrientation.portrait,
+    );
+
+    setUp(() {
+      session = PdfProbeSession();
+      viewport = const PdfViewport(
+        zoom: 1,
+        scrollX: 0,
+        scrollY: 0,
+        width: 400,
+        height: 800,
+        orientation: PdfOrientation.portrait,
+      );
+    });
+
+    test('the callback copy is fixed before a later list edit', () {
+      final lines = [_line('Hello', const Rect.fromLTWH(10, 20, 80, 12))];
+      session.onCallback(
+        _snapshot(text: 'Hello', lines: lines),
+        viewportNow: viewport,
+      );
+      lines[0] = _line('Changed', const Rect.fromLTWH(10, 20, 80, 12));
+      session.applyPending();
+      final anchor = session.anchor;
+      expect(anchor, isNotNull);
+      expect(anchor!.lines.single.text, 'Hello');
+      expect(PdfProbeSession.outboundRequestCount, 0);
+    });
+
+    test('an untagged clear does not drop a pending or committed anchor', () {
+      session.onCallback(_singleColumn(text: 'Keep me'), viewportNow: viewport);
+      session.onCallback(
+        _snapshot(text: null, lines: const []),
+        viewportNow: viewport,
+      );
+      session.applyPending();
+      expect(session.nativeCleared, isTrue);
+      expect(session.anchor?.lines.single.text, 'Keep me');
+      expect(session.annotationApplications, 1);
+
+      session.onCallback(
+        _snapshot(text: '', lines: const []),
+        viewportNow: viewport,
+      );
+      expect(session.anchor?.lines.single.text, 'Keep me');
+      expect(session.annotation, isNotNull);
+    });
+
+    test('a new unproven callback removes the previous anchor', () {
+      session.onCallback(_singleColumn(text: 'Keep me'), viewportNow: viewport);
+      session.applyPending();
+      session.onCallback(
+        _singleColumn(
+          text: 'Same sentence',
+          evidence: PageEvidenceKind.publicCurrentPageGetter,
+          linePage: 1,
+          controllerPage: 1,
+        ),
+        viewportNow: viewport,
+      );
+      session.applyPending();
+      expect(session.anchor, isNull);
+      expect(session.annotation, isNull);
+      final decision = session.decision;
+      expect(decision, isA<LocateRejected>());
+      expect(
+        (decision as LocateRejected).failure,
+        LocateFailure.pageIdentityUnproven,
+      );
+    });
+
+    test(
+      'leave stores the viewport at leave, and restore does not use it as a pass',
+      () {
+        session.onCallback(
+          _singleColumn(text: 'Second sentence'),
+          viewportNow: viewport,
+        );
+        session.applyPending();
+        viewport = const PdfViewport(
+          zoom: 2.5,
+          scrollX: 40,
+          scrollY: 80,
+          width: 400,
+          height: 800,
+          orientation: PdfOrientation.portrait,
+        );
+        final record = session.leave(viewport);
+        expect(record.viewport.zoom, 2.5);
+        expect(record.viewport.scrollX, 40);
+        expect(session.viewportAtSelection?.zoom, 1);
+
+        final plan = planRestore(record);
+        expect(plan.initialZoomLevel, 2.5);
+        expect(plan.initialScrollX, 40);
+        expect(plan.initialScrollY, 80);
+        expect(plan.initialPageNumber, 1);
+        expect(plan.usePageStorageKey, isFalse);
+
+        final unknown = ReadbackObservation.unknownMatchingGeometry(record);
+        expect(classifyRestore(record, unknown), RestoreVerdict.unverified);
+        expect(
+          classifyRestore(
+            record,
+            ReadbackObservation(
+              zoom: record.viewport.zoom,
+              scrollX: record.viewport.scrollX,
+              scrollY: record.viewport.scrollY,
+              width: record.viewport.width,
+              height: record.viewport.height,
+              orientation: record.viewport.orientation,
+              sentenceVisible: null,
+              highlightOnGlyphs: null,
+              cardOccludesSentence: null,
+              stableFrameCount: 3,
+            ),
+          ),
+          RestoreVerdict.unverified,
+        );
+      },
+    );
+
+    test(
+      'proposed numeric slack and geometry changes are not selectionRestored',
+      () {
+        final record = PdfLeaveRecord(
+          viewport: viewport,
+          anchor: const PdfAnchor(fileHash: 'hash-h', pageNumber: 2, lines: []),
+          annotation: null,
+          failure: null,
+        );
+        final closeButNotExact = ReadbackObservation(
+          zoom: viewport.zoom + 0.005,
+          scrollX: viewport.scrollX,
+          scrollY: viewport.scrollY,
+          width: viewport.width,
+          height: viewport.height,
+          orientation: viewport.orientation,
+          sentenceVisible: true,
+          highlightOnGlyphs: true,
+          cardOccludesSentence: false,
+          stableFrameCount: 3,
+        );
+        expect(
+          withinProposedUncalibratedTolerance(
+            leave: viewport,
+            observation: closeButNotExact,
+          ),
+          isTrue,
+        );
+        expect(
+          classifyRestore(record, closeButNotExact),
+          RestoreVerdict.failed,
+        );
+
+        final rotated = ReadbackObservation(
+          zoom: viewport.zoom,
+          scrollX: viewport.scrollX,
+          scrollY: viewport.scrollY,
+          width: 800,
+          height: 400,
+          orientation: PdfOrientation.landscape,
+          sentenceVisible: true,
+          highlightOnGlyphs: true,
+          cardOccludesSentence: false,
+          stableFrameCount: 3,
+        );
+        expect(classifyRestore(record, rotated), RestoreVerdict.unverified);
+      },
+    );
+
+    test(
+      'injected gates can reach selectionRestored only inside this test',
+      () {
+        session.onCallback(
+          _singleColumn(text: 'Second sentence'),
+          viewportNow: viewport,
+        );
+        session.applyPending();
+        final record = session.leave(viewport);
+        final injected = ReadbackObservation(
+          zoom: viewport.zoom,
+          scrollX: viewport.scrollX,
+          scrollY: viewport.scrollY,
+          width: viewport.width,
+          height: viewport.height,
+          orientation: viewport.orientation,
+          sentenceVisible: true,
+          highlightOnGlyphs: true,
+          cardOccludesSentence: false,
+          stableFrameCount: 1,
+        );
+        expect(
+          classifyRestore(record, injected),
+          RestoreVerdict.selectionRestored,
+        );
+      },
+    );
+  });
+
+  testWidgets(
+    'probe card stays outside the page slot and does not show an unproven sentence',
+    (tester) async {
+      final session = PdfProbeSession();
+      var viewport = PdfViewport.identity;
+      await tester.pumpWidget(
+        MaterialApp(
+          home: PdfOfflineProbeView(
+            session: session,
+            readViewport: () => viewport,
+          ),
+        ),
+      );
+
+      session.onCallback(
+        _singleColumn(
+          text: 'ALPHA-SENTENCE',
+          evidence: PageEvidenceKind.publicCurrentPageGetter,
+          linePage: 1,
+          controllerPage: 1,
+        ),
+        viewportNow: viewport,
+      );
+      session.applyPending();
+      await tester.pump();
+
+      expect(find.text('未能确认选区所在页'), findsOneWidget);
+      expect(find.text('ALPHA-SENTENCE'), findsNothing);
+      expect(find.text('离线占位，未请求模型'), findsOneWidget);
+      expect(find.text('原句已恢复'), findsNothing);
+
+      final page = tester.getRect(find.byKey(const Key('pdf-probe-page-slot')));
+      final card = tester.getRect(find.byKey(const Key('pdf-probe-card')));
+      expect(page.overlaps(card), isFalse);
+
+      viewport = const PdfViewport(
+        zoom: 2.5,
+        scrollX: 40,
+        scrollY: 80,
+        width: 400,
+        height: 800,
+        orientation: PdfOrientation.portrait,
+      );
+      await tester.tap(find.byKey(const Key('pdf-probe-leave')));
+      await tester.pump();
+      expect(find.text('离开时 zoom 2.5 x 40.0 y 80.0'), findsOneWidget);
+
+      final reopened = PdfProbeSession();
+      reopened.reopen(session.leaveRecord!);
+      await tester.pumpWidget(
+        MaterialApp(
+          home: PdfOfflineProbeView(
+            session: reopened,
+            readViewport: () => viewport,
+          ),
+        ),
+      );
+      expect(find.text('回位未验证'), findsOneWidget);
+      expect(find.text('原句已恢复'), findsNothing);
+      expect(reopened.annotationApplications, 0);
+    },
+  );
+}
diff --git a/test/pdf_public_snapshot_test.dart b/test/pdf_public_snapshot_test.dart
new file mode 100644
index 0000000..293717f
--- /dev/null
+++ b/test/pdf_public_snapshot_test.dart
@@ -0,0 +1,32 @@
+import 'dart:ui';
+
+import 'package:flutter_test/flutter_test.dart';
+import 'package:lingfer/pdf_probe/pdf_probe_models.dart';
+import 'package:lingfer/pdf_probe/syncfusion_selection_snapshot.dart';
+import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';
+
+void main() {
+  test(
+    'the public snapshot copies lines immediately and cannot mint fixture evidence',
+    () {
+      var reads = 0;
+      final snapshot = snapshotPublicSelection(
+        selectedText: 'Hello',
+        globalSelectedRegion: const Rect.fromLTWH(0, 0, 8, 8),
+        readControllerPageNumber: () => 1,
+        readLinesNow: () {
+          reads += 1;
+          return [PdfTextLine(const Rect.fromLTWH(1, 2, 3, 4), 'Hello', 2)];
+        },
+        pageSizesByReportedPage: const {2: Size(10, 20)},
+        fileHash: 'h',
+      );
+      expect(reads, 1);
+      expect(snapshot.evidence, PageEvidenceKind.publicCurrentPageGetter);
+      expect(snapshot.controllerPageNumber, 1);
+      expect(snapshot.lines.single.pageNumber, 2);
+      expect(snapshot.lines.single.text, 'Hello');
+      expect(snapshot.lines.single.pageSize, const Size(10, 20));
+    },
+  );
+}
```
