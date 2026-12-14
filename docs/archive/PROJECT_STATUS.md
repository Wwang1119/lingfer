# 语渡 Lingfer 项目状态与待办

## 计划与开发分支

2026-12-04 的 [v2 重建计划](PLAN.md)（[PR #5](https://github.com/Wwang1119/lingfer/pull/5)） 讨论英文原文阅读、轻量词注和生词复习。平台范围与 PDF 对照方式仍在讨论。现有 [Fold 随屏阅读（PR #1）](https://github.com/Wwang1119/lingfer/pull/1) 和 [PDF 定位实验（PR #2）](https://github.com/Wwang1119/lingfer/pull/2) 可用于对照评估；[PR #3](https://github.com/Wwang1119/lingfer/pull/3) 在 PDF 定位实验之上调整阅读界面。

## 完整阅读器内测

Android 已有微信 PDF 预览内随屏对照、系统文件导入和应用内 PDF 本页对照。Fold5 不同构建的逐项结果见[真机记录](verification/LIVE_READING_2_1.md)。iPhone 首次启动画中画仍需单独验收，见[首次浮窗交接](verification/ios-pip-handoff.md)。

## main 状态记录（2026-11-08）

以下内容来自当时的源码检查，当次未执行 Flutter 构建、设备回归或云端验证。

已有 Flutter 应用、多格式导入与阅读、移动端 OCR、AI 翻译及本地数据管理代码。应用与包名已使用语渡 / Lingfer。联网翻译由仓库中的 DeepSeek 代理提供。

### 当时的待办

- [ ] 修正探索页资源：`lib/catalog/catalog_data.dart` 引用的三本书和封面未随仓库提供，且相关书籍不在当前资源声明中。先补齐有明确使用条件的资源，或调整为实际可用书目。
- [ ] 在 iOS / macOS 分别完成导入、阅读、扫描、翻译、进度恢复与清理回归，记录 SDK、设备、命令和结果。
- [ ] 为解析、缓存、翻译错误处理与清理补充有实际行为覆盖的测试；当前只有基础界面测试。
- [ ] 整理发布配置：移除脚本对固定服务地址、团队账号和本机私钥路径的依赖，改为明确的本地配置入口并验证缺失提示。
- [ ] 清理已经被跟踪的构建报告 `android/build/reports/problems/problems-report.html`，并补对应忽略规则。
- [ ] 将较大的阅读页、扫描页按职责逐步拆分，每次保留可回归的完整流程。
- [ ] 核对 Android 及其他平台支持范围，再更新平台说明。
- [ ] 验证后固定 Flutter 版本，添加基础自动检查。

## 文档维护

功能概况与启动方式放在[根 README](../../README.md)，日常流程放在[开发说明](../development/DEVELOPMENT.md)，代理配置放在[云函数说明](../../cloudbase/deepseek_proxy/README.md)。新增任务写清触发条件、预期行为和完成验证，不用未执行的结果标记完成。

2026-11-08 的整理补充了以上文档入口及限制说明。仓库尚未选择开源许可证；依赖和内容素材需分别核对使用条件。
