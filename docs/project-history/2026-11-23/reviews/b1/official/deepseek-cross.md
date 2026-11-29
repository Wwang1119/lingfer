# 语渡 B1 官方独立交叉审查（DeepSeek 补审）

本轮只读 packet 与三家官方正文；未核远端、未运行编译/测试/控件/设备。以下把 packet diff 当作代码源文，三家全文当作观点，不把其中任何句子当作平台实测。14 个测试是 packet 自报，未创建 `SfPdfViewer`，不是本次执行证据；Linux/假控制器不能证明真机。

## 总判断

**撤回上轮“P0=0（仅按离线逻辑脚手架口径）”。按本轮 P0＝阻断宣布 B1 探针收口或进入 B2 的定义，我判 P0=6、P1=2。** 其中两项是范围/能力断点，四项是已证纯逻辑代码路径；均不是线上事故定级。

B1 当前仍是隔离离线逻辑脚手架，不是真实 `SfPdfViewer` 探针，也不是锁定 33.1.45 的 SDK、控件、设备或发布通过。全拒 `publicCurrentPageGetter` 是安全的失败关闭，但不能据此宣布“真实探针完成”。

## X1 重分级表

| 项目 | 本轮级别 | 独立判断与本人变化 | 主要源码依据 |
|---|---|---|---|
| 真实控件缺失、页面槽为占位 | P0-1：声明阻断 | 维持“它是逻辑脚手架”的事实；撤回其可称“探针收口”。不改生产入口是合理桩，但真实 `SfPdfViewer` 未创建时不能以探针完成措辞进入 B2。 | `pdf_offline_probe_view.dart:55-60`；`syncfusion_selection_snapshot.dart` 仅测试调用 |
| 页身份全拒 | P0-2：能力阻断 | 全拒安全，代码行为不是 SDK 错页证明；但它使真实成功路径零可达。作为“拒绝逻辑”可保留，作为“B1 真探针收口/B2”是能力断点。 | `syncfusion_selection_snapshot.dart:27`；`pdf_locate.dart:35-37` |
| 合成恢复成功、`stableFrameCount=0`、`annotation=null` | P0-3：已证代码路径 | 上轮我把它放在证据来源 P1；现升级。`classifyRestore` 不查 `record.annotation`、不查 `stableFrameCount`、不查 `record.failure`，注入三项 true 即可返回 `selectionRestored`。 | `pdf_restore.dart:38-62`；`pdf_offline_probe_test.dart:379-406`；`pdf_offline_probe_view.dart:19-27` |
| 旧 `leaveRecord`/`reopenVerdict` 代际复活 | P0-4：已证代码路径 | 接受 GPT 对此的 P0 判断；Neon 同样指出但列 P1，按本轮新定义我升 P0。新失败不清旧判词，`reopen` 不核对代次。 | `pdf_probe_session.dart:70-96` |
| 行框倒序、空白空锚与空白误清 | P0-5：已证纯逻辑路径 | 上轮我未列倒序/空白，现接受 Neon 核心，但限定：空白提交目前主要经 `externalFixture` 纯逻辑可达；空白回调误清已提交锚点则是 `isUntaggedClear` 的真实逻辑缺口。 | `pdf_locate.dart:72-99`；`pdf_text_norm.dart:9-41`；`pdf_probe_models.dart:72`；`pdf_probe_session.dart:43-66` |
| 无标签 `null` 后 pending 仍可提交、无显式关闭 | P0-6：已证会话路径 | 上轮 P1-1 升级。`onCallback` 清选只置 `nativeCleared`，不使 `frozenSnapshot`/`snapshotSeq` 失效；测试反而固定“pending 后 null 再 apply 必提交”。 | `pdf_probe_session.dart:31-46`；`pdf_offline_probe_test.dart:245-254` |
| 有限正值、同页尺寸一致、单维几何、空 anchor 测例 | P1-1：边界/测试缺口 | `_insidePage` 只判 `>0`，正无穷 `pageSize` 可过；未要求同页各行尺寸一致；无 viewport 有限正值校验；`proposed numeric slack` 用空行锚点作混淆变量。属收口前必修，但不单独构成真机误报。 | `pdf_locate.dart:54-67`；`pdf_probe_models.dart:14-31`；`pdf_restore.dart:3-10`；`pdf_offline_probe_test.dart:337-364` |
| `outboundRequestCount`/`annotationApplications`/分支覆盖 | P1-2：假证据与测试缺口 | `outboundRequestCount` 是 const 0，断言永真；`annotationApplications` 是赋值，不是真实重放计数。5 个 `LocateFailure` 零测试、源列表防篡改、单维几何变化均缺。 | `pdf_probe_session.dart:25,60,94`；`pdf_offline_probe_test.dart`；`pdf_public_snapshot_test.dart:10-31` |

## X2 页身份与真实控件

**维持我上轮的核心：**没有独立于 `controller.pageNumber` 的页证据时，公开路径继续全拒绝，是安全的失败关闭。**修正：**这只能证明“拒绝路径安全”，不能宣布“离线探针完成”。接受 GPT、DeepSeek 对全拒的“诚实能力边界”判断；接受 Neon 的“零可达/不能承担真实探针”作为能力阻断，但拒绝把它写成已复现 SDK 错页或生产线上故障。

`snapshotPublicSelection` 固定标记 `publicCurrentPageGetter`，`locateSelection` 对非 `externalFixture` 一律 `pageIdentityUnproven`，这不能悄悄放行；`externalFixture` 只能测试自己写入，生产适配不得制造；也不能贴一个假 SDK 页身份 API 来绕过。独立页证据至少要能把“当次手势、来源页、该页有序行框”关联起来，例如事件自身给出来源画布行，或有可信的当帧页到屏幕变换唯一命中手势区域；仅 `controller.pageNumber` 加同文仍不够。

若开展控件首探，最小增量应是：不注册生产入口的独立观察页，加载本地合成/样本 PDF 字节，挂载锁定 33.1.45 的 `SfPdfViewer`，接 `GlobalKey<SfPdfViewerState>`、`PdfViewerController`、`onTextSelectionChanged`，在回调同步复制真实回调、真实行列表、当时控制器页观察值和可获得的页面尺寸；不伪造 `pageSizesByReportedPage`。仍只报告拒绝的能力包括：独立页身份、真实页尺寸、真实行框顺序、多栏/旋转/CropBox、`addAnnotation` 后清选时序、真实 zoom/scroll 读回轨迹、可见性/字形覆盖/遮挡。可证伪测例：相邻页放同句并保留页标，在两页可见时选 B；只有 A 的当前页行或无法唯一对应到 B 时不得提交，即便文本相同。若 33.1.45 公开 API 确实无独立证据，只能上报阻塞和选型决策，不能写“SDK 必错”。

## X3 回位判词、夹具与代际

**维持并升级：**“夹具条件满足”必须与可上屏“原句已恢复”隔离。接受 GPT 对合成恢复和旧代复活的 P0，接受 DeepSeek 对证据来源未封闭的 P1 事实，但按本轮定义把假成功升级。`stableFrameCount=0`、`annotation=null`、合成布尔、`externalFixture` 均不得驱动 UI 成功文案；`stableFrameCount>=1` 本身也不是稳定性证明，它只是调用方提供的计数，仍须绑定同一 H、页、行框、恢复代次和真实观察来源。没有真实观察来源时，最多显示“夹具条件满足/离线状态机通过”，不得显示“原句已恢复”。

最小记录规则：给 `PdfAnchor`/恢复记录增加 `selectionEpoch`、`anchorGeneration`，观察记录也带 `restoreEpoch/source`；`leave` 若发现存在更新的未 apply pending，就记录“待定、无有效锚”或先结算，不能把旧 A 锚点配新 B 离开视野。任何新非空回调、失败定位、显式取消都清 `reopenVerdict`；旧 `leaveRecord` 可保留供显式历史回看，但自动恢复必须拒绝代次不匹配。`reopen(recordA)` 在 B 新代出现后不得隐式覆盖当前选择；同文 A→B→A 不得靠文本相等使旧记录生效。`annotationApplications` 应由接收端真实递增，不能赋值造假。显式回看旧记录不是恶意，关键是加“历史记录”标识、独立模式、不覆盖新选择。

可证伪补测：A 已提交→B 待定 leave→B 失败→迟到 `reopen(A)`，不得恢复旧成功判词、不得装回 A 覆盖新状态；旧 `reopenVerdict` 在新回调/失败后必须消失；同文 A→B→A 仍拒绝旧代；重复 `reopen` 不能重复计数。已证的是这些纯逻辑路径可达，不是设备已误报。

## X4 清选、空白、几何与测例

**清选与 pending：**维持我上轮“保已提交锚点”与“保未提交 pending 不同义”，并升级 pending 语义。无标签清选到达时，应使当前未提交 `frozenSnapshot` 失效（例如推进 pending 代次并令 `applyPending` 不得提交该代），但绝不撤销已提交锚点/标注；`applyPending` 必须查该失效标记。新增独立于 SDK 回调的用户动作 `cancelSelection()`/`dismissAnchor()`，显式清除 pending、锚点、标注、decision、leave/reopen 判词并推进代次。不能靠时间窗或自造来源猜 SDK。承认代价：程序性晚到 clear 可能误取消新 pending；为失败关闭，这是可接受的假阴性，可用“清选后必须再来一次新的非空回调才重新 arm”降低影响。补测：pending→null→apply 锚点为空；已提交→null 锚点仍在；pending→null→新非空→apply 只允许新代提交；显式取消后迟到 apply/reopen 不得复活。

**空白边界：**比较函数不改：仍只做 CRLF/CR→LF，整串首尾 ASCII 空格/LF 裁剪，不 NFC、不裁 TAB/NBSP。清选判定另写独立显式谓词，不调用泛 `trim()`：`null`、空串，或整串只由 CR、LF、TAB、SPACE、NBSP 组成时视为无标签清除；其他 Unicode 空白不擅自扩展。若要把边界写得更窄，也至少必须保证这些回调不能撤销已提交锚点。当前代码 `isUntaggedClear` 只认 `null/''`，纯空格、CRLF、TAB、NBSP 会走“新尝试”，无行时经 `applyPending` 失败并清掉旧锚点，这是已证逻辑缺陷。空白提交路径：ASCII 空格/LF 与同样空白行在 `externalFixture` 下经规范化可相等并提交空语义锚点；公开路径仍会 `pageIdentityUnproven`，但适配器逻辑仍错。TAB/NBSP 不被比较函数裁掉，单靠 TAB/NBSP 的行可因 `.isEmpty` 为假而被当作非空；因此 `locateSelection` 应拒绝规范化后为空或“仅清选空白”的行，且不得改变 `selectionTextsEqual` 的冻结规则。

**倒序行框：**`_orderUnproven` 只查正面积重叠或横向不相交，捕获序为 y=100 再 y=20 的竖直倒序可通过。应增加“捕获序自上而下单调”的局部约束（如对 i<j 要求前一框不高于后一框；具体以单列、未旋转、标准坐标页的非重叠行为边界）。这不是通用 PDF 阅读顺序算法；多栏、旋转页、竖排仍应失败关闭，真实误拒率未知。

**几何与测例：**`_insidePage` 必须要求 `pageSize` 有限且宽高>0，并要求同页各行尺寸一致；`PdfViewport`/`ReadbackObservation` 的 zoom、scroll、宽高、方向输入需有限正值校验，非法值不得产出有效 `planRestore` 或 `selectionRestored`。空 anchor 测例必须改成非空行、匹配 annotation、真实 exact numbers + true visuals 的阳性基线，再单变量改 zoom 0.005、scroll 0.5、annotation=null、stableFrameCount=0、仅改宽、仅改高、仅改方向，分别断言不得 `selectionRestored`。现有旋转例同时改三项且 anchor 为空，不能证明单条件覆盖。以上中，倒序、空白空锚、空白误清、无限 pageSize、classify 漏检是代码缺陷；其余分支缺失、源列表防篡改、单维几何等主要是测试缺口。

## X5 下一最小修补顺序与停止点

我同意“先离线逻辑与假绿，再会话/显式关闭，再另行最小真实控件与页身份可行性”的骨架，但收紧两点：先冻结声明边界，且真实控件观察壳必须独立于生产入口、不得以 `publicCurrentPageGetter` 放行或贴 `externalFixture` 充当 SDK 证据。

1. **声明边界与假绿隔离**：状态只写“离线逻辑脚手架 B1-L”，不写“探针收口/B2”。先隔离 `externalFixture`、合成 `ReadbackObservation` 与 UI“原句已恢复”；修 `classifyRestore` 对 annotation、stable 计数、failure、有限几何的检查，修空 anchor 测例。停止点：任何合成布尔、`stableFrameCount=0`、`annotation=null` 都不能出现“原句已恢复”。
2. **纯逻辑边界**：修倒序、空白空锚、清选空白谓词、无限 pageSize/同页尺寸一致；补 11 个 `LocateFailure`、重叠/贴边、单维几何、源列表篡改反例。停止点：非法输入均失败关闭，比较函数规则未被泛化。
3. **会话与显式关闭**：清选失效 pending、保留已提交锚点、新增显式取消；`leave/reopen` 绑定代次并清理旧判词；补 A 已提交→B 待定 leave→B 失败→旧 A reopen，以及迟到重放、同文 A→B→A、重复 reopen 测试。停止点：旧记录只能显式历史回看，不能隐式覆盖新选择。
4. **最小真实控件观察壳**：另起不注册生产入口的本地 PDF 观察页，锁定 33.1.45，记录真实回调、行列表、页面尺寸可得性、`addAnnotation` 清选时序、离开/重开读回轨迹；页身份无独立证据仍只报告拒绝。停止点：观察报告完成即停，不冻结容差、不接联网/缓存、不宣布真机或发布通过。
5. **B2 及以后**：只有独立页证据、真实观察和目标设备首探另行通过后才讨论；网络、缓存、撤销删书尚未接线，不报已有泄露；后续发送/上屏/落盘三点校验仍需原子或串行提交。

**本次不实施、不改代码、不进 B2、不定案。** 最终停止点是：上述 P0/P1 未修、真实控件未观察、页身份未独立证明之前，不能宣布 B1 探针收口，也不能以 Linux/假控制器/14 个未创建 `SfPdfViewer` 的测试替代真机证据。