# 语渡 v2 文档索引

[2026-12-26 双端检查点](checkpoint-2026-12-26.md)记录当前代码、验证范围及待办。此分支维护 Flutter 客户端、离线数据、AI 代理和账号服务。[产品路线图](https://github.com/Wwang1119/lingfer/tree/main/docs/roadmap)在 `main` 分支。

## 发布与维护

- [iOS 更新、Android 最终验收、备案和维护清单](https://github.com/Wwang1119/lingfer/blob/main/docs/release/README.md) · [v2 双端功能同步与旧版功能去向](v2_platform_parity_and_legacy_features.md)

## 架构与开发

- [v2 分层、导入和词注架构](ARCHITECTURE.md) · [开发指南](DEVELOPMENT.md)
- [AI 代理部署与验证](../server/proxy/README.md) · [旧版、v2 与账号后台架构图](https://github.com/Wwang1119/lingfer/blob/main/docs/architecture/system_architecture.md)
- [北京 ECS、备案与邮箱验证码计划](https://github.com/Wwang1119/lingfer/blob/main/docs/operations/backend_rollout_plan.md)

## 邮箱账号

- [账号 API、SQLite 与发信配置](../server/auth/README.md) · [客户端代码](../lib/features/auth/) · [邮箱登录测试](../test/features/auth/email_auth_flow_test.dart)

## 版本计划与交接

| 阶段 | 文档 |
| --- | --- |
| V2.6 PDF 阅读器专项 | [修复计划](v2_6_pdf_reader_repair_plan.md) · [专项交接](v2_6_handoff_prompt.md) |
| V2.5 | [阶段计划](v2_5_detailed_plan.md) · [阶段交接](v2_5_handoff_prompt.md) |
| V2.3 与早期规划 | [迭代修订](v2_iteration_plan_revised.md) · [v2 产品与任务规划](PLAN.md) · [想法池](IDEAS.md) |

## 技术记录

- [PDF 重排技术决策](decisions/pdf.md) · [词注与大书性能实测](perf.md)
- [公版书单来源与许可](../assets/books/SOURCES.md)
