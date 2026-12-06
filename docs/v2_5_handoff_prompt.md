# 交接提示词：语渡 V2.5

> 用法：把本文件全文，连同 `docs/v2_5_detailed_plan.md` 一起贴给执行方。第一条消息即这一整段。

---

你在 `/Users/wangyexiang/Documents/MacBook Air/Wang/项目/语渡` 这个 Flutter 项目里继续开发「语渡 Lingfer」。这是一个面向中国学生/研究者的英文阅读 + 生词学习 App，Android 与 iOS 双端，主力测试机是 Samsung Galaxy Z Fold5（内屏与外屏都要测）。

当前分支 `main`，HEAD `906e1e1`（v2.4 Phase E 已提交）。工作区里有一批**未提交的 Phase F 原版 PDF 阅读器**改动（`lib/features/importer/domain/pdf_page_layout.dart`、`lib/features/reader/ui/pdf_native_reader_view.dart`、`pdf_page_overlay_painter.dart`、`pdf_page_gloss_controller.dart`、`reflow_paragraph_viewport.dart` 等）。**第一件事是提交这批改动**，commit message 以 `feat(pdf):` 开头，然后才开始新工作。

## 你要读的文件

1. `docs/v2_5_detailed_plan.md` —— 唯一执行依据，包含产品定义（第一部分）、按身份的体验设计（第二部分）、逐项技术方案与验收标准（第三至七部分）。**不要跳过第一、二部分直接写代码**，否则会重复过去几轮的错误（同一个旋钮为不同用户设了冲突的默认值）。
2. `docs/ARCHITECTURE.md`、`docs/DEVELOPMENT.md` —— 架构与开发约定。
3. `docs/decisions/` 下的技术选型记录，尤其 PDF 重排选型。

## 执行顺序（严格按此，不要并行）

- **G0**：提交 Phase F → 修 PDF 词序（递归 XY-Cut）、字符下标、取句与段落提取，补双栏单测。
- **G1**：阅读模式三档（学习/阅读/对照）+ `books.reading_mode` 迁移到 schemaVersion 3 + 密度拆分 + 工具栏切换。
- **G2**：逐页缩放 + 指针计数门控；PDF 标记化（删行间中文）；流式与 PDF 选区（`SelectionArea` / 双水滴手柄 / 框选）。
- **G3**：胶囊 + 半屏抽屉；`passage_explain.v1` 与 `contextual_translate.v1` 两个服务端任务；上下文信封；流式返回。

每阶段完成后再进入下一阶段，按计划末尾的验收项逐条自测。

## 硬性约束

- **不要做的事**（计划 2.4 节已列理由）：PDF 行间压字号硬塞中文；本页生词条；导入时预提取全文缩写表；自研流式选区手柄；按词缀猜离线首义；合并译文与导读为一个请求。
- **五条法律**（计划 1.4 节）：介质决定策略；自动中文必须稳定；中文只在点词或请求译文时出现；自动中文可一键关且按书记住；阅读时不考试。
- **不新增全局开关**。用户能感知的"学习/阅读/对照"就是唯一的模式选择。其他能力按模式改默认值。
- 数据库改动必须带迁移测试，并在真机上用"旧版本覆盖安装"验证生词、进度不丢。当前 `schemaVersion = 2`。
- 服务端新任务必须带 prompt 版本文件与 `test/cases.json` 用例；`ALLOWED_TASKS` 在 `server/proxy/index.js:19`。
- 现有的 `README`、注释风格、`LingferTokens` 设计 token、`LingferStrings` 文案常量都要沿用，不要硬编码字符串和颜色。
- 提交粒度按阶段，不混提交；不要 force push，不要改动 `v1` 相关历史代码。

## 交付要求

每阶段结束时给我：

1. 一份简短的变更说明（改了什么、为什么、哪里没做）。
2. `flutter analyze` 与 `flutter test` 的原始结果（有失败就贴失败输出，不要只说"通过了"）。
3. 一张需要我在 Fold5 上手动验证的清单（从计划对应阶段的验收项摘出来，改写成我可以照着点的操作步骤）。
4. 该阶段涉及 AI 的，给出实际调用的 token 数与耗时。

遇到计划里没写清楚、或者实现中发现计划本身有问题的，**先停下来告诉我**，不要自行扩大范围或改产品定义。
