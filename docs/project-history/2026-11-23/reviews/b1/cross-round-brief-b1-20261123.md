# 语渡 PDF 原版连读原型 · B1 交叉审查简报

状态：只做交叉审查，不定案、不改业务代码、不合并、不发布、不进入 B2。本简报不是官方模型意见。审查者必须完整阅读并全文内联（1）同一份 B1 审查包，（2）下表三家**可计票官方独立正文**。不得用本简报、摘要、执行方评论、内部推理或首次 DeepSeek 空正文代替原文。

时间：2026-11-23，Asia/Macau。产品方向与阶段 A 裁决仍有效，本轮不重开：保留 `main` + Syncfusion 33.1.45；不合并浮层 PR #1；回位成功须同时满足原句在视野、高亮压在那些字形、默认短卡不遮挡、恢复离开时而非选句时的视口；公开路径不得用裸 `selectedText` 或重排兜底；页身份须独立于控制器当前页。B1 已完成的是契约收紧加隔离离线脚手架，不是真机或发布通过。

## 1. 材料与基线

- 仓库：`https://github.com/Wwang1119/lingfer`
- 原型基线 `origin/main`：`3363596398d9c1fd89c8f6799f5af25b7cdf31ce`，`syncfusion_flutter_pdfviewer` 锁定 33.1.45。
- 分支 `cursor/pdf-original-reading-plan-4662`，PR https://github.com/Wwang1119/lingfer/pull/2 未合并。
- 契约提交：`9bf515f0d7f49c0e0aedd89c64a7eeafc97475b7`
- 实现提交：`9d42e38f4a6b6ec105909b97f7863ef5b48ea8e3`（仅新增 `lib/pdf_probe/` 与两份探针测试，未接生产入口、联网或持久化）。
- 共享审查包：`/workspace/lingfer-pdf-dev-review-20261123/b1-review-packet.md`，62262 字节，SHA256 `da267660ee1d206668a91f243a10115b319fe88df4f5ecea0eabbf5274c0c26c`。必须全文内联并反抽核 hash。
- 两份辅助 diff 已是该 packet 的连续子串，不必再单独重复粘贴，但须再核 hash：
  - `b1-contract.diff` 16285 字节，SHA256 `4c74410fcd0c55b686b2dc1c2739ebb7216f5bbaf719ccbbbae24ebee940f786`
  - `b1-implementation.diff` 40686 字节，SHA256 `8b530554ba59de5fc64d0df661a65b8079c69b0bd60bd0b384b06be5903f0717`
- 未合并 PR #1 仍为 `54ffd35e205e3e8fd7ad18e1310af13333487f1d`，不是本切片实现起点。
- 材料自报：定向分析无问题；全库分析仍有 10 条既有问题（在未改的 `reading_screen.dart`）；两份新测试 13 通过，另加既有首页测试 1 通过。这些测试均未创建 `SfPdfViewer`、未加载真实 PDF。交叉不得把它们写成 SDK、设备或发布通过。

## 2. 三家官方独立审查（仅下列全文可计票）

必须从下列路径读取**完整官方正文**并全文内联，字节级核对 SHA256。执行方 md、协作员转述、内部 reasoning 均不可代替。

| 来源 | 官方正文路径 | SHA256 | 规模 | 调用要点 |
| --- | --- | --- | --- | --- |
| DeepSeek（补审） | `/workspace/lingfer-pdf-dev-review-20261123/deepseek-b1-independent-retry-evidence/answer.md` | `ef788edb92db3a4cc722a9ec988543082ba1f82d4d13475f3ef3e55546112436` | 2685 字符，4769 字节，887 汉字 | 一次 POST HTTP200、`finish=stop`、content 非空；id `356e116d-7054-439c-96ea-da1224dbe99e`；`deepseek-flash` thinking/max、max_tokens 32000；usage 输入 17881、生成 31993（reasoning 30680）。packet 全文实际内联。 |
| GPT | `/workspace/lingfer-pdf-dev-review-20261123/gpt-b1-independent-official-output.txt` | `d7d50a96b4ec46e7e5eed04cd356f2f3c000ce5a2768b1637cf0adb3712fca4b` | 3258 字符，7402 字节，1812 汉字 | 一次 POST，无重试无降级，`gpt-6.2-astra` max/standard/background completed；resp `resp_0792169d0962f711006b042f8b5e3887d2a97ed8050d583db5`；usage input 17450（3 未缓存 + 17447 半小时写）/ output 19561（reasoning 17392）。packet 全文实际内联。 |
| Neon | `/workspace/lingfer-pdf-dev-review-20261123/neon-b1-independent-output.txt` | `7396fc990658e9173b3e9bec228c51eeca4d60ef3f04b59c2e45ba83d9975ef8` | 15908 字符，25564 字节，4179 汉字；文末有唯一完整标记 `<<<NEON_B1_INDEPENDENT_COMPLETE>>>` | 20:19:58–20:25:29 Asia/Macau，duration 318.859 秒，SUCCESS，returncode 0，工具 0，无重试。init.model `gemini-4-neon-xhigh`；命令请求 `--effort xhigh`，init 未回显 effort；thinking_tokens 不是 effort 枚举证据。conversation `64f2f462-314b-4f95-860a-36d04e518f07`。usage input 28615 / output 33472 / thinking 26072 / cache 0 / total 62087。packet 全文实际内联。 |

**不得计票：** `/workspace/lingfer-pdf-dev-review-20261123/deepseek-b1-independent-evidence/answer.md` 是首次独立调用的空正文（HTTP200 但 `finish=length`，32000 生成 tokens 全为 reasoning）。该证据必须原样保留，交叉中不得当作 DeepSeek 意见，也不得用其内部推理代替补审正文。

执行方报告（`deepseek-b1-independent-retry.md` 的执行者段落、`gpt-b1-independent-execution-notes.md`、`neon-b1-independent.md` 的 B 节等）不是第二票，不得内联为官方意见。

## 3. 协调方整理的表面共识与分歧（须用原文核验，可反驳）

下列归纳只供对照，不代替原文。请确认、修正或推翻，不要复述本列表就算同意。

看起来接近的方向：

1. 当前 B1 是隔离的离线逻辑脚手架，不是可拖选的真实 `SfPdfViewer` 探针；13 个探针测试加 1 个既有首页测试不构成锁定版 33.1.45 的 SDK、控件或设备通过。
2. 未接生产入口、未联网、未做结果持久化，属于本阶段应保持的范围，不能据此宣称探针已收口或可进入 B2。
3. 公开适配路径在现有证据下返回 `pageIdentityUnproven` 并拒绝提交，是失败关闭，不是已经复现了 SDK 错页。
4. 用注入布尔或 `externalFixture` 得到 `selectionRestored` / 界面「原句已恢复」，不能证明画面已回位；空行锚点会让拟议容差测例失效。
5. 无标签 `null`/空回调保护已提交锚点的同时，未提交 pending 仍可能被 `applyPending` 提交；几何校验对非有限或正无穷页尺寸等边界不足。
6. 下一步至少需要先修离线逻辑与假绿测例，并在有真实控件、独立页证据和目标设备观察之前，不冻结正式容差、不接联网短卡或持久化。

需要逐项重判的分歧（分级标准：P0 指阻断「宣布 B1 探针收口」或进入 B2，不是线上事故定级）：

- **P0 计数：** Neon 列出 4 项 P0；GPT 列出 3 项 P0；DeepSeek 写「P0=0（按 B1 声明的离线隔离范围）」并列出 3 项 P1。P0=0 是否只在该范围内成立，是否等于「离线脚手架目标已达成」，必须对照三家原文重判，不得照抄计数。
- **无真实控件是否为 P0：** Neon P0-1 认为现有探针只是脚手架，不能承担「离线探针」进入下一阶段。DeepSeek 称它是「合格的逻辑脚手架，不是实际控件探针」。这是范围声明，还是阻断收口的缺陷？
- **页身份全拒绝：** Neon P0-2 称为生产适配路径的零可达死路。GPT 与 DeepSeek 将其视为诚实的能力边界，并强调尚无真实成功路径，但不能说成已复现 SDK 错页。
- **回位夹具与旧代复活：** Neon P0-3 与 GPT 第二项 P0 都指出注入布尔可在缺少稳定读回或标注时仍报恢复。GPT 另将「A 已提交 → B 待定时 leave → B 失败 → 迟到的 A reopen 可复活旧代/旧成功判词」列为 P0。Neon 将代际/`reopen` 滞留放在 P1-2。DeepSeek 将证据来源未封闭列为 P1-3，且未把旧代重放单列为 P0。
- **行框倒序与空白规范化：** Neon P0-4 同时写入「竖直倒序/乱序漏检」以及「纯空白规范化可提交空锚点并误撤已提交锚点」。GPT 将空白边界与行框有限性主要放在 P1，并指出空锚点测例混淆。DeepSeek 要求修正空锚点测例，并将有限正值/同页尺寸一致性列为 P1-2，未将倒序提升为 P0。
- **无标签清选：** 三家都看到 pending 可能被保留并随后提交。DeepSeek P1-1 认为现有测试把「保已提交」与「保未提交 pending」当成同义，违反 B1.2。请判断最小修补是「清 pending、留已提交、另给显式关闭」，以及程序清选会不会误取消新选择。

## 4. 交叉问题（请逐项回答，并引用官方原文而不是本简报）

**X1. 重新分级。** 读完三家官方正文后，对上述争议项逐条判定：P0、P1、本阶段合理范围、或不是缺陷。特别说明：你是否仍坚持自己原先的 P0 计数；若修订，改了哪一条、为什么。不要用执行方保留意见替代另一家官方正文。

**X2. 页身份与真实控件。** 在没有独立于 `controller.pageNumber` 的页证据之前，公开路径继续全拒绝，是否足够安全、可否作为本阶段收口？还是必须先做最小真实 `SfPdfViewer` 观察壳，才能宣布离线探针完成？若开展控件首探，最小增量应是什么，哪些仍然只报告拒绝？

**X3. 回位判词、夹具与代际。** 「夹具条件满足」和可上屏的「原句已恢复」应如何隔离？`stableFrameCount=0`、`annotation=null`、合成布尔或 `externalFixture` 是否一律不得驱动 UI 成功文案？旧 `leaveRecord`/`reopenVerdict` 的最小绑定与失效规则是什么？请给出可证伪补测，而不是设备已误报的说法。

**X4. 清选、空白、几何与测例。** 统一一份最小修补：无标签信号如何处理已提交项与 pending；是否需要显式「取消本次选句」；空白/CRLF/TAB 与 `isUntaggedClear` 的边界如何写死；空锚点容差测例如何改写；有限正值、同页尺寸一致、单条件几何变化要补哪些反例。指出哪些已是确定缺陷，哪些只是测试缺口。

**X5. 下一最小修补顺序与停止条件。** 给出你建议的、三家可以共同接受的顺序和明确停止点。是否同意「先修离线逻辑与假绿测例，再修会话/显式关闭，再考虑最小真实控件与页身份可行性；未完成前不进 B2、不接生产、不联网/持久化、不冻结正式容差、不宣布真机或发布通过」？若不同意，给出更严或更松的替代，并说明另两家原文为何不足。

回答时请标明：共识、分歧、你坚持的最小修正、可证伪验收，以及不确定性。不要重开产品方向，不要把 Linux 夹具或 14 个未创建 `SfPdfViewer` 的测试当成移动端或 SDK 通过，不要虚构已跑设备结果。本轮仍不改仓库、不合并、不发布、不调用除本次交叉外的新模型。

## 5. 调用与落盘要求

一次调用，失败则停止并报告，不自动重试、不降级、不充值、不改仓。官方非空全文与执行方判断必须分开保存。输入须完整内联本简报以及第 1–2 节的审查包和三家可计票官方正文（字节级核对 SHA256），不得内联首次 DeepSeek 空正文、任何内部 reasoning 或执行方评论。完成后回复：官方正文路径、输入 hash、模型与 effort 边界、完整性证明、usage，以及（若适用）费用或本开发流预算累计。

DeepSeek 特别要求：官方审查必须写在最终 content 里并完整结束（`finish=stop`、content 非空）；推理不得占满全部生成额度导致正文为空或被截断。若再次出现空正文或 `finish=length` 截断，停止并报告，不要自动再试。
