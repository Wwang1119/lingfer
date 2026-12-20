# 语渡产品与开发路线图

**读懂一篇英文论文，记住读过的词，下次再读时少一点打断。**

2026-12-20 更新。先做 [AI1 修复 DeepSeek 查词与翻译](08-deepseek-and-platform-parity.md#ai1-修复-deepseek-查词与翻译) 和 [P4 同步 iOS 和 Android 功能](08-deepseek-and-platform-parity.md#p4-同步-ios-和-android-功能)。本次核对的 [v2 代码基线](https://github.com/Wwang1119/lingfer/tree/05fd23ecb5962ae228b90c0c18d0befe9c632e16) 为 2.7.1（43）。执行时复核最新提交。已发布能力和上线进度见[发布清单](../release/README.md)。

## 一次真实的使用过程

周二，读者打开一篇双栏论文，点开 `significant`，看到它在这一句中指「统计显著」。觉得字小，就在词卡上放大，保留原句和出处加入复习。周五，他从原句再认这个词。下次读到同一用法时，语渡根据复习结果减少提示。遇到日常语境的「重要」时，仍可单独收藏这个意思。

有人只偶尔读一篇文章。允许他直接阅读、查词和复习，不要求注册、不要求每日打卡。遇到难文献时，导读要能带人回到证据所在的原文。

## 从哪一项开始

每个编号可以独立交接。先完成一个可验证的改动，保留截图、测试和未通过项，再决定是否开始下一项。已提交的功能仍需在候选包上复核。双端功能同步与账号数据同步分别验收。

| 建议顺序 | 任务与交付 | 前置条件与完成信号 |
| --- | --- | --- |
| 1 | [AI1 修复 DeepSeek 查词与翻译](08-deepseek-and-platform-parity.md#ai1-修复-deepseek-查词与翻译) | 对齐构建配置和代理协议。两端真机能区分同词不同语境，翻译、解读和断流重试通过，旧客户端仍可用 |
| 2 | [P4 同步 iOS 和 Android 功能](08-deepseek-and-platform-parity.md#p4-同步-ios-和-android-功能) | 同一提交出包，核对实际安装版本。可先做离线回归，再用 AI1 的服务逐项核对完整流程 |
| 已提交，纳入 P4 | [R1 词卡字号、R2 中文词注、R3 设置与文案](01-reading.md) | 读者在词卡内调字号，引导和正文注释对齐，设置能预览结果 |
| 已提交，纳入 P4 | [P1 书架加号、P2 双端底栏、P3 阅读工具栏](02-platforms.md) | 先确认四个操作可用，再做材质和动效。保留可回退版本，按平台分别验收 |
| 并行 | [G1 老版本升级、G2 账号与发布](#发布前的独立检查) | 任何公开更新前用有数据的旧版验证。登录未接通时不展示不可用入口 |
| 3 | [L1 原句复习、L2 本机词汇档案、L3 自适应注释](03-learning.md) | L1 已提交，随 P4 复测原句复习和出处跳转。L2、L3 验证个性化规则、离线使用和撤销 |
| 4 | [S1 账号隔离、S2 词汇同步、S3 进度同步](04-sync.md) | L1/L2 数据结构稳定，私测登录可用。跨设备同一轮复习只推进一次 |
| 扩量前 | [C1 存储测算、C2 同步负载与恢复演练](05-capacity.md) | 从合成数据到隔离环境实测，分别报告容量和并发 |
| 远期 | [D1 论文导读、D2 大文档与后续想法](06-document-guide.md) | 按需探索。每条重要结论可跳回原文，缺页有明确提示 |
| 追加 | [B1 英文原著、B2 横向翻页、B3 排版与续读](07-books-and-pagination.md) | 用一篇完整短篇和一本多章原著验证。横翻和竖滚都能查词、跨章并回到原句，单独验收，不阻塞本轮更新 |

## 已确定的取舍

- 保留 Flutter/Dart 共享业务和可复用页面。底栏、菜单、转场和系统交互按平台设计。iOS 优先验证系统材质，Android 保留自己的操作习惯。用真机对比决定哪些控件值得原生实现。
- 先做好阅读和原句复习。本机可以形成档案，登录后由用户选择同步范围。首轮同步不含原书、图片、全文、所有查词流水或 AI 缓存。
- 暂不开发充值、订阅、会员分级、广告或支付入口。模型调用仍要有预算和失败保护。全文导读和整本文件云存储都不作为近期发版条件。

## 发布前的独立检查

### G1 · 保护已有书库

1. 使用可恢复的测试设备与自有样本，在公开版 1.2.9 准备 TXT、EPUB、带文字层的 PDF、DOCX、扫描册。为支持的类型记录书名、页或段、书签、高亮和实际存在的生词数据。保留可复核的旧数据副本，并验证能恢复。测试中不卸载旧版。
2. 对照 `lib/features/importer/data/v1_migration_service.dart`。当前只扫描 EPUB/TXT/PDF 并重新导入，读取失败可能被跳过并标记整轮结束。检查旧目录、旧偏好键和文件关联。逐书记录成功或可重试的失败，只有在新库校验通过后才确认完成。保留原文件，不能支持的格式要给出明确的保全和恢复路径。
3. 同一应用标识原地升级，逐项比对，再测低空间、导入中断、强退重开、重复执行。无重复书、无静默跳过、无错绑。阅读位置因排版改变时以原句或段落核对。另测全新安装。关键数据无法恢复时暂停公开更新，不依赖降级自动找回。
4. 检查「书架 → ＋ → 浏览精选原著」。内置文件需要用户主动添加。离线测试内置三份选读、重复添加、取消和书架筛选，区分需联网下载的书目。

### G2 · 账号与上线

[账号部署记录](../operations/backend_rollout_plan.md)与[发版清单](../release/README.md)分别维护服务和商店要求。区分私测、内部 TestFlight 与公众访问。只在有可用测试地址和授权收件人的私测包验证发码、收信、验码、重启、退出与删号。公开版需核对备案、HTTPS、审核访问、隐私和 AI 声明。先支持登录的版本须明示学习内容仍在本机。验证账号故障时仍能阅读。

## 交给下一位开发者或 AI

复制下面一段，替换任务号即可。规划在 `main`，从开发分支工作时可直接打开[路线图原文](https://github.com/Wwang1119/lingfer/tree/main/docs/roadmap)。

> 阅读语渡 main 分支 docs/roadmap/README.md 和对应分册。本轮先做 AI1，按 [双端验收表](08-deepseek-and-platform-parity.md)记录结果，供 P4 复测。先核对最新 v2 代码、相关测试和已有未提交改动，复现问题并留下基线。按验收条件完成最小改动，新增能捕获原问题的测试。检查同一功能的 iOS、Android 路径，列明实测平台与未测项。交付修改文件、测试结果、前后对比、风险和回退办法。若现有实现已满足目标，用证据说明。仅在明确安排部署或发布的任务里操作线上服务或分发。

按任务挑选已有回归测试。以下路径相对 v2 项目根目录，执行前先按该分支开发说明配置工具链。以下测试配合 AI1、P4 的真机验收表使用。

```sh
flutter analyze
flutter test test/core/ai/ai_client_test.dart
node --test server/proxy/test/proxy.test.js
flutter test test/app/bottom_nav_p2_test.dart test/features/library/bookshelf_add_menu_p1_test.dart test/features/reader/reader_toolbar_p3_test.dart
flutter test test/features/reader/word_lookup_font_size_r1_test.dart test/features/vocab/l1_multi_context_review_test.dart
flutter test test/features/onboarding/onboarding_migration_perf_test.dart
flutter test test/app/app_shell_and_theme_test.dart
flutter test test/features/lexicon/lexicon_and_gloss_test.dart test/features/vocab/sm2_and_vocab_test.dart
flutter test test/core/db/app_database_test.dart test/features/auth/email_auth_flow_test.dart
python3 -m unittest discover -s server/auth/tests
```

维护时，新增想法写入[远期列表](06-document-guide.md)，有明确使用场景、输入输出和验收方法后再排期。每次完成记录任务号、提交、日期、设备与系统、证据位置、遗留问题。区分「已实现」「已真机验证」「已发布」。公开记录只用合成或获准展示的样本。
