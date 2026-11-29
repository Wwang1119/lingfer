# 语渡产品策略第1轮补救：官方 GPT Astra 评审记录

时间均换算为 Asia/Macau（UTC+8）。本文件把「官方 API 返回原文」和「执行方独立判断」严格分开。官方模型本轮 status 为 `completed`，有完整可见正文，可引用为 GPT / Astra 意见的只有第二节原文。执行方判断不得标为官方模型意见。

本轮依据：父代理核验用户于 2026-11-23 13:59 Asia/Macau（UTC+8）回答 t62s306，批准用现有 OpenAI 赠额再做一次提高输出上限的补救，仍不充值。用户另称本轮不用逐次再问、额度还有几十美元——后者仅为用户陈述，不是余额核验。实际只发起一次 POST，之后仅 GET 同一 response id。未改仓库或账单，未充值，未降级，未自动再 POST，未读取其他评审方结论。首轮 `gpt-round1*` 文件未被覆盖。

提交前费用上限已按组装输入与 2026-11-23 官方标准短上下文费率写入 `/workspace/lingfer-product-strategy-20261123/gpt-round1-retry-cost-estimate.json`：输出 32000×$40/M=$1.28，保守输入按 30 分钟缓存写入 $10/M 约 $0.30，合计上限约 **$1.578**。无明确额度不足信号，故按授权继续。实际用量估算见下文，低于该上限。余额仍不可由本次调用确定。

---

## 一、调用记录

### 1. 请求配置

- 接口：`https://api.openai.com/v1/responses`
- Organization：`org-OCiXRoW2zyNifSbZWde5GGY4`
- Project：`proj_alp8Z3ymZcV0LvRs0CEk2g7y`
- 请求 model：`gpt-6.2-astra`
- reasoning：`effort: max`，`mode: standard`
- `background: true`
- `max_output_tokens: 32000`
- 未启用 pro、工具或额外计费档
- POST 次数：1（无重试）

### 2. 返回字段

- response id：`resp_03d9d55fc3f4977e006b03d6e9541487d288da3796c2f621d6`
- 返回 model：`gpt-6.2-astra`
- 返回 reasoning：`{"context":"all_turns","effort":"max","mode":"standard","summary":null}`
- 说明：`summary` 为 null **不代表没有内部推理**。本轮 `output_tokens` 20910，其中 `reasoning_tokens` 18667，可见正文另计。
- status：`completed`（`completed_at` 有值，`incomplete_details` 为 null，error 为 null）
- `background`: true
- `service_tier`: `default`
- 官方 `created_at`：1795413737，即 2026-11-23 14:02:17 Asia/Macau（UTC+8）
- 官方 `completed_at`：1795414218，即 2026-11-23 14:10:18 Asia/Macau（UTC+8）
- 创建 HTTP：200，request id `req_507beb1b87004fc4a30ae61e5a1de790`
- 末次 GET HTTP：200，request id `req_06ba627caa4c40378767f4d6d1514b29`
- GET 轮询 32 次，约 485.31 秒后进入 completed

### 3. 用量与费用估算

官方费率来源（2026-11-23 查阅）：
- https://developers.openai.com/api/docs/pricing
- https://developers.openai.com/api/docs/models/gpt-6.2-astra
- https://developers.openai.com/api/docs/guides/prompt-caching

标准短上下文：未缓存输入 $8/M，缓存命中 $0.4/M，30 分钟缓存写入 $10/M，12 小时缓存写入 $20/M，输出 $40/M。官方说明缓存写入**不是**叠加在未缓存输入之上，同一 token 只按其中一种口径计。

- input_tokens：21209（cached_tokens：0；cache_write_tokens：21206，全部为 ttl_30m；其余 3 个 token 按未缓存输入）
- output_tokens：20910（其中 reasoning_tokens：18667）
- total_tokens：42119
- 主口径估算（写入不叠加）：(3×8 + 21206×10 + 20910×40) / 1,000,000 = **$1.048484**
- 若把非命中输入全部按 $8 计、忽略写入加价：约 $1.006072（仅作对照，不以它替代官方写入口径）
- 实际赠额余额无法由本次调用确定，不保证资金来源。用户所称「还有几十美元」不是核验结果。

### 4. 输入是否完整纳入

是。组装时已断言三份全文都嵌在模型输入中，未做删改。

| 文件 | 字节 | SHA256 |
| --- | ---: | --- |
| 审计副本 `/workspace/lingfer-product-strategy-20261123/source-audit-54ffd35.md` | 26752 | `4c2e41c68cdb547a897d576b4db081ec0a0f0b5dd4d7f07806f88485029ce3d2` |
| 竞品当前最新版 `/workspace/lingfer-product-strategy-20261123/competition.md` | 25197 | `7980ded614d50f3d9e45410d5c23b30a97081594920c12be8caa700eb1d2ec9b` |
| iOS 补证 `/workspace/lingfer-product-strategy-20261123/ios-screencapture-supplement-54ffd35.md` | 16569 | `ff472a48cfdf1db70b5573e1acc9b1bc0e3f8e5c83a9c93cc2f70ddb418b4e0f` |
| 完整模型输入 `/workspace/lingfer-product-strategy-20261123/gpt-round1-retry-input.txt` | 73547 | `5cacc475a8d9e970855e84febc4621fe7dc4b17e1d8ef63fff587b2088beb58c` |

审计哈希与首轮首次成功读取一致。竞品含末尾 11-23 增补。补证含 iOS 27 守卫与固定 commit 链接，已全文送入，不是摘要。敏感信息扫描未发现需删除项。

### 5. 可见正文长度

- 官方可见文本：3639 个字符，其中汉字 1822 个
- 目标约为 2500 字；实际汉字少于该目标，但 status 为 completed，文末收束完整，未见 `max_output_tokens` 截断
- 原文另存：`/workspace/lingfer-product-strategy-20261123/gpt-round1-retry-official-output.txt`

---

## 二、官方返回原文（gpt-6.2-astra）

以下从官方 `output_text` 原样抄录，一个字不改。这是本轮唯一可引用为官方 GPT 意见的正文。

**裁决：首发选导入精读，只在 iPad 上验证一篇有文字层的外文 PDF。** 成功不是“译出了一屏”，而是学生能指出作者在哪一句、在什么条件下得出了什么结论，然后接着读。Android 单页救援后置，iPhone 延后，不做两套镜像功能。

评审基线是未合并 PR #1 的 head `54ffd35e205e3e8fd7ad18e1310af13333487f1d`（`2.1.2+16`），没有进入其 base `feat/screen-reading-redesign`，更没有进入仍为 1.2.9 的 `main`。本轮没有编译、复跑测试或真机验收。源码能追到 TXT/EPUB/DOCX 取正文、书内查译、本地收藏与固定间隔复习；PDF 查译靠 Syncfusion 返回非空 `selectedText`。图片 OCR 是另一个入口，不是 PDF 阅读器已经能识别扫描页。

### 双端各做一件事

**iOS / iPadOS：在自己打开的论文里，读懂一个论断并能指回原句。** 用户付出找文件、离开熟悉的批注环境、导入和划选的成本；换来的是同一篇里多次释疑不用反复截图，下次也有文件和原页可查。iPad 是这项任务的旗舰：屏幕用来同时保留原段、表格或脚注，不是多放几个按钮。理想结果是选句后按需看短译，模型推断另列；“差异不显著”不能被解释成“没有差异”。收起仍在同段，主动保存才留下“文件＋PDF 页序＋逐字原句＋当时释义”。这是验收目标，不是已交付声明。iPhone 首轮延后：小屏逐页截图、分享、再切回，不是连续精读；宿主只分享链接而无正文时，扩展也拿不到文章。

**Android：当原 App 不给选字、拿不到文件但允许截图时，只解当前页的一个卡点就回去。** 后置试验先用系统截图、到语渡选图、本机 OCR、对照静态原图。收益是不搬书；代价是每次截、切、选、回，还可能要重找位置。静帧能说明“解释的是图中哪句”，未必说明“出自哪篇哪页”，所以不选它做学术首发。现有零件不等于已有一键闭环。若改走现有投影入口，还要悬浮窗权限和**每次 MediaProjection 会话**的系统同意，不是每帧授权，也不是永久授权。代码没有无障碍服务；隐形热区收到 `ACTION_DOWN` 后再改窗口旗标，不能证明底下的阅读器滚了。受保护黑屏就停，不绕过。

**不选苹果实时读屏，是产品取舍，不是断言苹果不能捕屏。** 附件 A 的“16+”有误：[Flutter 的 `supportsLiveCapture`](https://github.com/Wwang1119/lingfer/blob/54ffd35e205e3e8fd7ad18e1310af13333487f1d/lib/features/companion/screen_reader_bridge.dart#L14-L16) 对所有 iOS 为真，桥接 `start` 返回 true 只表示打开准备页。[按钮触发的原生 `start()`](https://github.com/Wwang1119/lingfer/blob/54ffd35e205e3e8fd7ad18e1310af13333487f1d/ios/Runner/LiveScreenCapture.swift#L323-L356) 在 `#if canImport(ScreenCaptureKit)` 内再守 `#available(iOS 27.0, *)`；不能 import 就不建选择器。[捕获类](https://github.com/Wwang1119/lingfer/blob/54ffd35e205e3e8fd7ad18e1310af13333487f1d/ios/Runner/LiveScreenCapture.swift#L1324-L1337) 也标为 `@available(iOS 27.0, *)`，检查 `picker.isAvailable` 后调用 `present()`，取得用户选择的 filter 才添加 `.screen` 输出并启动 `SCStream`。工程标 15.5、设备 SDK 弱链接；16.0/16.2 分别涉及 Vision 自动辨语和 Live Activity，都不是捕屏门槛。Apple 将框架和选择器标为 iOS/iPadOS 27+，[官方样例](https://developer.apple.com/documentation/screencapturekit/capturing-screen-content-on-ios) 标 Xcode 27+ 且要求 27+ 设备；不再需要 ReplayKit 广播扩展。**该 SHA 没有 `xcodebuild` 或真机收帧证据。** PiP 即便启动也是语渡绘制的译卡视频，不是贴在原文坐标上的可点浮层。

两端还要算隐私成本。本机识图不等于本机讲解：按源码及同意文案，图片不随 AI 请求上传，但联网时相关 OCR 文字、选段、词及上下文经腾讯云中转给 DeepSeek，云端留存未知。屏幕共享不代替联网同意；拒绝后只承诺原文、已有缓存及适用的离线英语词义，不为一句疑问默认外发整稿。

### 有多少不可替代性？

以下是竞品官方声明，不是同机实测；网页标价也不是当地到手价。**普通屏译几乎可替代。** Circle 已有整屏以及滚动、切 App 翻译，Fold5 在更新名单不等于当地设备一定有滚译。Lens/Google Translate 已能处理图片。苹果有选字翻译和 Live Text；Accessibility Reader 的跨 App 基础读听与翻译要分开：iOS 26 的基础读听不等于 27 上满足 Apple Intelligence 机型、语言和地区条件的翻译。系统的“any app”也不是授予语渡的权限。

**论文端同样没有已证实的独占能力。** 要中文版文件，DeepL 文件翻译更对题；要双语 PDF，沉浸式翻译已有标准 PDF 路径，Pro 还声明支持扫描、公式识别及多栏重排。Readwise 移动端已有 1–3 词的上下文 Lookup，不必每查必存；SciSpace 已声明高亮解释和带文内引用的回答；学生在 Zotero 里原本就能读 PDF、批注并复用引文。语渡可争的只有一个**体验差值**：少离开原文，就能分清作者原话、译文和推断，隔天找证据也不用重搜。若 Zotero 加系统选译或现成精读工具一样顺，学生没有理由另开一个阅读器。

### 范围裁剪

- **核心：** 单文件入口、保原版式、按需释读、收起回到同段、自愿保存可反查的片段。选区串栏、公式上下文不足、扫描页无字时明示限制，不靠模型补猜。
- **砍掉：** 常驻坐标热区与滑动透传承诺、PiP/灵动岛读卡主线、无来源聊天、让用户先选模型或考试等级的前置步骤。
- **后置：** Android 静页实验、iPhone、扫描 PDF 整合、词卡复习、跨设备库与 Zotero 双向同步。已有代码不是首发理由。

### 可证伪的去留标准

我同意用“能否继续原文”作准，反对把扫描教材、数字论文和小说混成一个完成率，或用权限就绪后的“两击、几秒”代表换工具的总成本。以下是**拟议门槛，均未执行**：

1. **首周验正确性。** 在真机用合法数字 PDF 预标 20 处卡点，含双栏、脚注、否定、数值和单位。由双语评阅者核对，至少 18 处须释义正确且收起回到原段，其余须明确失败。扫描页等负例另列；错引原句、翻反结论、显示旧页译文或未经同意传云，任一例阻断发布。
2. **验证是否值得导入。** 拟请 12 名确有外文阅读任务的学生，用等难异文、平衡顺序，对比各自在该设备可用的最强流程，如 Zotero 加系统选译、沉浸式 PDF，解释任务则纳入 Readwise 或 SciSpace。盲评理解和原句定位；从文件还在原工具时计入导入、同意、等待和回找，拒绝导入也记未完成。至少 8/12 人同时做到理解与定位得分不降、总中断时间减少至少 20%，才继续投入。
3. **验证会不会自选。** 再观察两周：至少 8 人有新的适合材料才做判断，其中至少三分之二无提醒再次选语渡；机会不足记未知，机会足而不达标则停止独立精读器投入，不靠加格式补救。Android 后置试验须对照机上实际可用的 Circle 或系统图译，计入截图切换或新会话授权；同样正确却不能更快回读，就砍救援。

仍不确定的不是还能接多少 API，而是学生是否真的需要这条出处、并愿为它改变阅读习惯。上述小样本只决定是否再投一轮；真实使用规模、留存、付费意愿和 PMF 均未知。

---

## 三、执行方独立判断（不是官方 GPT 输出）

以下是执行方在阅读三份全文与官方可见正文之后的判断，**不得标为 DeepSeek、GPT 或 Astra 意见**，也不能当作四方共识。

### 同意官方正文的主要裁决

- 基线必须钉在未合并的 `54ffd35`，不能当 `main` 或真机/编译通过。PDF 目前只靠选区，扫描页不是阅读器内 OCR。这些与审计、补证一致。
- 附件 A「iOS 16+ 捕获」应纠正为：捕获路径有 `canImport(ScreenCaptureKit)` 与运行时 / `@available(iOS 27.0, *)` 守卫；Flutter `supportsLiveCapture` 对所有 iOS 为 true，并不构成 27 保护。16.0/16.2 是 Vision / Live Activity，不是捕屏门槛。没有 ReplayKit 广播扩展不能否定 27+ 的官方路径。该 SHA 仍无 `xcodebuild` 或真机收帧证据。PiP 是合成译卡视频，不是原文坐标浮层。
- 首发不应做两端镜像，也不该把跨 App 活屏当旗舰。Circle、Accessibility Reader、沉浸式翻译、Readwise、SciSpace、DeepL、Zotero 都是真实竞品；不能声称已有独占能力。可争的只是「少离开原文、分清原话/译文/推断、还能回到出处」这一未证实的体验差。
- 词汇复习、活屏/PiP 主线、Zotero 全库同步、先选模型或考试等级，都不应进入首发核心。同意文案已写云端留存未核实，联网讲解不是「图留本机」就能掩盖的。
- 反对把扫描教材、数字论文和小说混成一个完成率，也反对用权限就绪后的「两击、几秒」代表换工具的真实成本。小样本只决定是否再投，不能包装成 PMF。

### 与事实包及官方正文的分歧或收窄

1. **支持「iPad 导入精读先做楔子」，但标题里的「只验证一篇有文字层的 PDF」过窄。** 正文第一关实际写的是预标 20 处卡点，已比「一篇」更像样。执行方建议明确用一小批合法数字 PDF（双栏、脚注、否定句、单位），而不是单篇版式。扫描教材可以像官方说的那样另列负例，不计入首周通过率；但若产品故事仍包含「教材」，应事先承认首发还不覆盖扫描页，避免用文字层 PDF 的结果外推。
2. **Android「唯一核心任务」与「后置试验」不宜并列成已经在做的双旗舰。** 官方把 Android 写成「不可选字时的单页救援」，随即又把它后置，这在发布顺序上是对的。更干净的说法是：本轮首发核心只有 iPad 精读；Android 救援在 iPad 路径被证伪或证实之前，不占用首发范围。若对照 Circle / 系统图译不能更快、更准地回到原句，就按官方门槛砍掉，而不是因为代码里已有投影和浮层就保留主打。
3. **iPhone 延后同意，但不要把分享入口从地图上抹掉。** 官方指出仅分享链接时扩展拿不到正文，这是代码事实。若稍后做轻入口，必须把「有正文/图片才继续、否则明确失败」写进验收，而不是假设分享总能带上论文。
4. **事实包第六节的 95%、p50≤3 秒、改善≥25% 等数字，官方改成了更贴任务的 18/20 正确回位、8/12 理解与定位不降且中断减少≥20%。** 执行方同意改口径，不把旧数字当已裁定门槛。这些仍然只是拟议，均未执行。
5. **可见正文约 1822 字，短于约 2500 字的目标，但不构成「无有效正文」。** 必答项已覆盖，文末完整。不得因此再自动 POST。

### 仍不确定

- 目标学生是否真愿把论文从 Zotero / 原 PDF 工具导入语渡。
- 选区在双栏、公式、脚注上的错配率，本轮没有真机或案例集结果。
- Fold5 当地是否具备 Circle 滚译，以及语渡救援在对照后是否仍有回位优势。
- 目标设备/地区的 Accessibility Reader 翻译是否可用；iOS 27 覆盖率如何。
- 腾讯云中转与 DeepSeek 的留存和费用能否向用户讲清楚。

---

## 四、文件清单（gpt-round1-retry 前缀，未覆盖首轮）

- 本评审记录：`/workspace/lingfer-product-strategy-20261123/gpt-round1-retry.md`
- 调用记录：`/workspace/lingfer-product-strategy-20261123/gpt-round1-retry-call.json`
- 完整输入：`/workspace/lingfer-product-strategy-20261123/gpt-round1-retry-input.txt`
- 提交前费用估算：`/workspace/lingfer-product-strategy-20261123/gpt-round1-retry-cost-estimate.json`
- 官方原始 JSON：`/workspace/lingfer-product-strategy-20261123/gpt-round1-retry-raw-response.json`
- 官方可见输出：`/workspace/lingfer-product-strategy-20261123/gpt-round1-retry-official-output.txt`
- 持久 response id：`/workspace/lingfer-product-strategy-20261123/gpt-round1-retry-response-id.txt`

后续交叉复核需另一次明确安排；本次补救批准不扩展为再 POST。
