# 语渡 Lingfer v2 性能与大书压测记录（`docs/perf.md`）

测试环境：macOS Apple Silicon / Flutter `3.41.9` / Dart `3.11.5`（对应基准用例见 `test/features/lexicon/lexicon_and_gloss_test.dart`、`test/features/importer/importer_test.dart` 与 `test/features/onboarding/onboarding_migration_perf_test.dart`）。

## 关键指标实测

| 评估项 | 计划目标（`docs/PLAN.md`） | 实测结果 | 实现机制 |
| --- | --- | --- | --- |
| **离线词典体积（`lexicon.db`）** | `< 15 MB` | **`4.17 MB`**（42,432 词条、34,612 词形映射） | `WITHOUT ROWID` 紧凑主键表 + `VACUUM` 整理 |
| **单章 5,000 词 `selectGlosses` 耗时** | `< 50 ms` | **`< 15 ms`**（预编译语句 + 内存 LRU 缓存命中后 `< 5 ms`） | 纯 Dart 正则切词 + `sqlite3` 同步预编译查询，零网络与零大模型开销 |
| **500 页 EPUB（1,525 段）导入入库** | `< 3,000 ms` | **`< 600 ms`** | `Isolate.run` 后台解析 + Drift 单事务 `batch.insertAllOnConflictUpdate` |
| **2,000 页大书（80 章 / 6,080 段）章节打开耗时** | 无卡顿秒开 | **窗口加载 `< 30 ms`** | `ReaderSessionHelper` 滑动章节窗口：仅加载当前章及前后各 1 章（共 3 章约 228 段）进入内存，避免一次性挂载整书 Widget 树 |
| **注释防重叠排版计算** | 滚动无明显掉帧 | 按段落 ID 缓存 `WordGloss` + `TextPainter` 行内优先级碰撞裁剪 | 同一行内注释间距 `< 4px` 时自动丢弃低优先级词注，绝不重叠且不越出页边距 |

## 动态字号与多主题检查

- **三套阅读主题**：浅色（`#FBFAF7`）、米黄（`#F5EEDC`）、深色（`#141518`）全部颜色均收敛于 `lib/app/theme/tokens.dart`，全项目业务代码零硬编码色值。
- **系统大字号适配**：在 `TextScaler.linear(1.4)` 下通过自动化组件树回归，无文字截断或 `RenderFlex overflow` 异常。
