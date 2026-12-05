# 语渡 Lingfer v2 架构说明（`docs/ARCHITECTURE.md`）

## 1. 系统分层架构

语渡 v2 采用 **Feature-First + Clean Layering（`ui` / `domain` / `data`）** 架构，使用 `flutter_riverpod` 管理状态、`go_router` 集中管理路由、`drift`（SQLite）统一持久化所有阅读与学习数据，并将离线词典分级与云端大模型语境能力解耦。

```mermaid
flowchart TD
  subgraph UI["表现层 (UI Widgets, <=80行 build)"]
    Onboard["OnboardingScreen\n3步引导 + 实时词注预览"]
    Shelf["LibraryScreen\n继续阅读 + 3列书架 + 12本公版书单"]
    Reader["ReaderScreen\n章节滑窗 + 行间轻注释 + 原版PDF对照"]
    Lookup["ConnectedWordLookupSheet\n词典秒开 + AI语境释义"]
    VocabUI["VocabScreen & ReviewScreen\n生词本 + SM-2原句挖空卡片"]
  end

  subgraph Domain["领域层 (Pure Dart Domain)"]
    GlossAlg["selectGlosses\n7步分词/还原/定级/控密算法"]
    LayoutAlg["resolveNonOverlappingGlosses\n同行碰撞裁剪与页边距约束"]
    PdfReflow["PdfReflowEngine\n去页眉页脚/连字符拼合/学术分节"]
    Sm2Alg["Sm2State.next\n标准SM-2 + 凌晨4点换日线"]
  end

  subgraph Data["数据与基础设施层 (Data & Core)"]
    DriftDB[("AppDatabase (drift SQLite)\nbooks / chapters / paragraphs\nknown_words / vocab_entries\nreview_states / ai_cache / highlights")]
    LexiconDB[("ECDICT lexicon.db (4.17 MB)\n42,432 words + 34,612 forms")]
    NativeIOS["iOS 原生插件通道\nVisionOcrPlugin + PdfKitPlugin"]
    AiClient["AiClient (唯一 HTTP POST 出口)\nSHA-256 缓存 + X-Install-Id + 重试"]
  end

  subgraph Cloud["CloudBase 服务端代理 (server/proxy/)"]
    Proxy["DeepSeek 任务代理 v2\n单设备/IP 每日300次 + 全局5000次上限\nsense / translate / ocr_cleanup JSON校验"]
  end

  UI --> Domain
  UI --> Data
  Domain --> LexiconDB
  Data --> DriftDB
  Data --> NativeIOS
  AiClient --> DriftDB
  AiClient --> Proxy
```

---

## 2. 离线行间轻注释流水线（`selectGlosses` + `TextPainter`）

v1 依赖大模型按段标注生词，存在延迟高、消耗 Token、断网不可用、标注标准飘忽的问题。v2 将行间注释改造为 **100% 本地确定性流水线**：

```mermaid
flowchart LR
  P["英文原文段落"] --> T1["1. 正则分词\n记录起止偏移与句首位置"]
  T1 --> T2["2. 词形还原\nECDICT forms表 + 屈折词尾回退\n非句首大写生词判专有名词跳过"]
  T2 --> T3["3. 词表定级\nzk(1)..gre(7) 取最低考试标签\n无标签低频词(>20,000)记为8"]
  T3 --> T4["4. 过滤与再遇见分流\n生词本词直接标 revisit\n剔除 <=用户等级 / 已认识 / 停用词"]
  T4 --> T5["5. 密度与优先级控制\n低(1/40) 中(1/20) 高(1/10)\n按等级降序+词频排名优先保留"]
  T5 --> T6["6. 行内防重叠渲染\nTextPainter 测算词框\n同行碰撞丢弃低优先级词注"]
```

- **零大模型依赖**：翻页与切换密度（低 / 中 / 高 / 关闭）完全本地实时计算，5,000 词章节耗时 `< 15 ms`。
- **大模型专注高价值语境**：仅在用户**点词查语境义（`sense`）**、**长按翻译单段（`translate`）**或**清洗拍照 OCR 断行（`ocr_cleanup`）**时按需调用，且结果写入 SQLite `ai_cache` 永久复用。
