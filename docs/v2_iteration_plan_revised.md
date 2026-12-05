# 语渡 Lingfer V2.3 迭代计划（修订版）

> 基于原计划 `v2_iteration_plan.md`（真机 Fold5 首轮反馈）+ 对 V2 源码（commit `021bbb2`）的逐项核对修订。
> 修订原则：先修数据与闭环，再接 AI，再做外观；每阶段都有可在真机上逐条验证的验收标准。

---

## 〇、源码核对结论（相对原计划的更正）

| # | 原计划判断 | 核对结果 |
| :-- | :-- | :-- |
| 虚线不消失 | `selectGlosses` 先判生词本再判已认识 | ✅ 属实：`lib/features/lexicon/domain/gloss_selector.dart:159` 命中 `vocabLemmas` 后直接 `continue` |
| 复习页按钮空白 | 一行 4 按钮被挤裁字；未翻面就能评分 | ✅ 属实：`lib/features/vocab/ui/review_screen.dart:215` |
| 复习页“只有一条横线” | 原计划归为 UI 问题 | ⚠️ **漏了数据问题**：`lib/features/vocab/domain/sm2.dart:96` 在 `sentence` 为空时返回 `______`。很可能收词时没存下原句，需先排查 |
| 语境义不可用 | 编译未注入代理地址 | ✅ 属实：`lib/core/ai/ai_client.dart:81` 需同时有 `DEEPSEEK_PROXY_URL` 与 `APP_SECRET`（`--dart-define`） |
| 微信打不开 | Manifest 无文件接收过滤器 | ✅ 属实：仅有 MAIN 与 PROCESS_TEXT |
| 数据库 | 原计划未提 | ⚠️ `schemaVersion = 1`，迁移逻辑为空；新增字段必须写正式迁移 |
| 服务端任务 | 原计划提到新增 `paragraph_sense` | ⚠️ `server/proxy/index.js` 目前只有 `sense / translate / ocr_cleanup`，需新增任务、prompt 文件与测试用例 |

---

## 一、阶段划分（调整后顺序）

| 阶段 | 内容 | 理由 |
| :-- | :-- | :-- |
| **A0 快速验证** | 用 `--dart-define` 注入 proxy 地址打包，真机验证点词语境义 | 半小时即可看到效果，先验证 prompt 质量 |
| **A 学习闭环修复** | 生词状态 + 虚线消隐 + 复习页重构（含原句为空修复） | 当前最影响核心体验的 bug |
| **B 微信 / 系统导入** | Android + iOS 文件接收、SHA-256 去重续读 | 独立、量小，是读论文的主入口 |
| **C DeepSeek 语境引擎** | 段落批量语境义预取 + 查词卡深度解析 + 开发者 Key 入口 | 依赖 A0 验证过的 prompt |
| **D 书架管理与封面** | 重命名、分类、真封面 / 首页缩略图 / 生成式封面 | 低风险 |
| **E UI 焕新** | `+` 抽屉、悬浮底栏、全局视觉规范 | 先出截图确认，再铺开 |

---

## 二、各阶段方案

### A0：快速验证（不改代码）

- 部署现有 `server/proxy`（或本地起），打包时注入：
  `flutter run --dart-define=DEEPSEEK_PROXY_URL=... --dart-define=APP_SECRET=...`
- 在真机挑 10 个熟词僻义样例（如 *address a question*、*contemporary disciplines*）检查 `sense` 输出质量，记录到 `docs/perf.md` 或新建 `docs/ai_sense_samples.md`。

**验收**：点词卡片显示“在这句话里的意思”，10 个样例中 ≥8 个准确。

---

### A：学习闭环修复

#### A1 排查并修复“原句为空”
- 追踪收词链路（`word_lookup_sheet.dart` / `connected_word_lookup_sheet.dart` → `vocab_service.dart:47`），确认 `sentence` 在哪些入口为空（如 PDF 重排、OCR、onboarding 迁移的 V1 数据）。
- 修复所有入口，保证保存时带上原句与 `paragraphId`。
- 存量空句词条：若有 `paragraphId`，用段落文本 + `extractSentenceAroundOffset` 回填；否则标记为“无原句”，复习时走兜底题型（展示单词 + 音标，四选一中文义）。

#### A2 生词状态与数据迁移
- `vocab_entries` 新增 `status TEXT NOT NULL DEFAULT 'learning'`（取值 `learning | mastered`），新增 `masteredAt` 可空。
- `schemaVersion` 1 → 2，在 `onUpgrade` 中 `addColumn`；补 `test/core/db/app_database_test.dart` 迁移测试（用 v1 数据库快照升级后数据不丢）。
- **概念统一**（避免 `known_words` 与 `mastered` 两套逻辑打架）：
  - 未收录词点「我认识」→ 写 `known_words`（全书不标注）。
  - 生词本内的词点「我认识 / 已掌握」→ `status = mastered`，**同时**写入 `known_words`。
  - 「重新学习」→ `status = learning`，并从 `known_words` 删除。
  - 复习连续达标（`intervalDays >= 21`）→ 自动 `mastered`。
- `selectGlosses`：只把 `status = learning` 的词放进 `vocabLemmas`；`mastered` 词走 `knownLemmas` 过滤，正文不再画虚线、不标小字。

#### A3 生词本页面
- 顶部分段：`学习中 (n)` | `已掌握 (n)`；已掌握列表保留来源书与原句，可一键「重新学习」。
- 待复习数量只统计 `learning`。

#### A4 复习页重构：原句四选一 + 当场回炉
- **题面**：进度条 `3 / 10` + 来源书名；大字展示原句，目标词高亮（不再挖空；挖空作为可选进阶模式，可后做）。
- **选项**：4 张整行宽圆角卡，纵向排列，最小高度 48dp。
  - 正确项：`contextSense` 优先，否则词典核心义。
  - 干扰项：从词库抽取同词性、`level ± 1` 的词义；**排除与正确项有相同汉字的选项**（ECDICT 无同义词数据，用此近似）。
  - **格式统一**：正确项与干扰项都规整为 ≤5 个汉字、不带词性标记、去掉括号注释，避免靠长度/风格猜出答案。
  - 底部文字按钮「想不起来，直接看解析」。
- **作答后**：
  - 选对：亮绿 + 展开音标、原形、完整释义、原句译文；按钮「下一个」（SM-2 `grade = 4`）与「太熟了，标为已掌握」。
  - 选错 / 想不起来：标红误选 + 标绿正确项，展开解析；按钮「记住了，稍后再测」；SM-2 记 `grade = 1`，该词插回本轮队列 3~4 题之后。
  - **SM-2 只记第一次作答成绩**，回炉重测不再写分；本轮全部选对一次才算完成。
- 补单测：队列回炉逻辑、干扰项生成（数量、去重、同字排除）、首答计分。

**阶段 A 验收（真机）**
1. 收一个词 → 复习页能看到完整原句，没有“一条横线”。
2. 对生词本中的词点「我认识」→ 返回正文，虚线与小字立即消失；生词本「已掌握」里能找到它。
3. 复习页：未作答前看不到任何自评按钮；选错的词在本轮 3~4 题后再次出现。
4. 从旧版本覆盖安装后生词数据完整。

---

### B：微信 / 系统「用其他应用打开」

#### Android
- `AndroidManifest.xml` 注册 `VIEW` + `SEND` 过滤器：`application/pdf`、`application/epub+zip`、`text/plain`、`application/octet-stream`。
- `MainActivity` 设为 `singleTask`，同时处理**冷启动**（`getIntent`）和**已在后台**（`onNewIntent`）两种情况。
- 原生层在持有临时 URI 读权限期间流式拷贝到沙盒；通过 `OpenableColumns.DISPLAY_NAME` 取真实文件名。
- **校验文件头**（`%PDF`、EPUB 为 ZIP `PK` + `mimetype`）；`octet-stream` 且不是支持格式时给出明确提示，不静默失败。
- 参考 V1 `PdfShareActivity.kt` / `PdfShareInbox` 的实现迁入 V2 导入管线。

#### iOS
- `Info.plist`：`CFBundleDocumentTypes`（PDF / EPUB / TXT）、`LSSupportsOpeningDocumentsInPlace`。
- `AppDelegate` / `SceneDelegate` 处理 `open url`，从 `Inbox` 目录取文件导入后清理。

#### 去重
- 导入时计算文件内容 SHA-256，`books` 表新增 `contentHash`（随 A2 的迁移或单独 v3 迁移）。
- 已存在 → 不新建，直接打开并跳到上次进度。

**阶段 B 验收**
1. 微信聊天里的论文 PDF →「用其他应用打开」→ 语渡：书名为原文件名，直接进入阅读页。
2. 同一个 PDF 再打开一次：书架仍只有一本，跳回上次进度。
3. 语渡在后台 / 已被杀进程两种情况都能成功。
4. 发一个 `.docx` 给语渡：给出“不支持此格式”提示。

---

### C：DeepSeek 语境引擎

#### C1 段落批量语境义（`paragraph_sense`）
- 服务端新增任务：`server/proxy/prompts/paragraph_sense.v1.txt` + `index.js` 分支 + `test/cases.json` 用例。
  - 输入：`{ paragraph, words: [lemma...] }`（2~6 个）；输出：`{ lemma: "≤5 字语境义" }`，严格 JSON 校验。
- 客户端缓存键：`task + promptVersion + paragraphHash + words`，写入 `ai_cache`。
- **触发策略**：滚动停止后（debounce ~300ms）预取**可见段落 + 后续 1~2 段**；不按“手指停留”判断。
- **防排版跳动**：优先在段落进入视野之前完成替换；若已可见，仅在新旧注释宽度相近时原地替换，否则等段落离开视野后再更新（或注释区固定宽度省略显示）。
- 离线 / 未配置：保持本地词典注释，不报错不转圈。

#### C2 查词卡深度解析（升级 `sense`）
- 顶部「在这句话里的意思」（词性 + 释义），可选一句 ≤25 字语境点拨；下方折叠完整词典词条。
- 若该段已有 `paragraph_sense` 结果，先秒出，再异步补全点拨。
- 收词时把 `contextSense` 一并存入生词本（供复习页做正确项）。

#### C3 配置入口
- **正式通道**：`server/proxy`（设备限流、每日预算、服务端 prompt）。
- **开发者通道**：仅 debug 包或隐藏开发者入口（如设置页版本号连点 7 次），可填自有 DeepSeek Key 直连或自定义网关，Key 存系统加密存储；**release 包不编译该入口**。
- 注意：`APP_SECRET` 打包在客户端可被提取，真正防线是服务端限流与预算上限。

#### 不做
- ~~按词缀（-tion / -ate / -ous）调整离线首义~~：`-ate` 等后缀名词、形容词大量存在，误判率高；语境义交给 DeepSeek。

**阶段 C 验收**
1. 打开一篇论文，滚动停下后 1~2 秒内可见段难词小字变为语境义，正在读的段落不跳动。
2. 重新打开同一章节：注释直接命中缓存，无网络请求。
3. 飞行模式：正常显示词典注释，无错误提示。
4. release 包中找不到 Key 配置入口。

---

### D：书架管理与封面

- **分类**：`全部 | 我的导入 | 精选原著`。`books.sourceType` 已存在，确认内置书单书有可区分的取值（如 `catalog`），没有则在迁移中补。排序：最近阅读 / 最近添加 / 书名。
- **管理菜单**（长按或 `•••`）：重命名书名与作者 / 备注；删除（保留生词记录、清理本地文件）。
- **封面**：
  1. EPUB：解析 `content.opf` 的 `cover-image`，存入 `coverPath`。
  2. PDF：Android `PdfRenderer` / iOS `PDFKit` 渲染第 1 页缩略图 + 小 `PDF` 角标；导入时异步生成，不阻塞打开。
  3. 兜底：按书名哈希映射 6 套低饱和色系的生成式封面（书脊压槽、衬线书名、作者署名）。
- 存量书：首次启动后台补生成封面。

**验收**：微信导入的论文显示首页缩略图；重命名后书架、继续阅读卡、生词来源同步更新；分类筛选结果正确。

---

### E：UI 焕新

**流程：每个界面先出静态效果截图（浅色 / 深色、Fold5 外屏 / 内屏），确认后再实现。**

- **`+` 添加内容**：替换 `CupertinoActionSheet` 为圆角底部抽屉（顶部抓手）；卡片式列表：图标底托 + 主标题 + 说明 + 箭头（导入文档 / 拍照识字 / 浏览书单）。
- **底部导航**：悬浮胶囊底栏，选中项胶囊底托 + 轻微动效。
  - `BackdropFilter` 在安卓上开销大：需在 Fold5 内屏实测滚动帧率，掉帧则降级为半透明纯色 + 阴影。
  - 所有页面列表底部预留底栏高度 + 安全区的内边距，避免最后几项被遮挡。
- **全局规范**：按钮最小高度 48dp；禁止多按钮水平硬挤（超过 2 个改纵向）；浅色模式用柔和阴影代替实线边框；阅读页保持沉浸，不受本阶段影响。

**验收**：截图确认稿与实现一致；Fold5 内屏书架滚动无明显掉帧；所有列表末项可完整显示。

---

## 三、通用要求

- 每阶段结束：`flutter analyze` 无新增告警、`flutter test` 全绿、Fold5 真机按验收清单逐条过一遍，再提交推送。
- 涉及数据库变更的阶段必须带迁移测试，并在真机上用“旧版本 → 新版本覆盖安装”验证数据不丢。
- 服务端新任务必须带 prompt 版本号与测试用例。

## 四、已拍板事项

1. **DeepSeek 接入**：正式走 `server/proxy`；应用内填 Key 仅限 debug / 开发者入口，release 不包含。
2. **段落精修触发**：滚动停止后预取可见段 + 后续 1~2 段，避免可见段落排版跳动。
3. **复习默认题型**：原句高亮 + 四选一中文语境义，选错本轮回炉；前提是 A1 先修复原句为空。
