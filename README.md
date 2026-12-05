# 语渡 Lingfer v2

**帮中国大学生读得下英文原著、论文与教材，顺手把生词带走。**

语渡 Lingfer v2 是一款使用 Flutter 构建的 iOS（含 iPad）英文原文阅读应用：阅读英文时自动为超出你当前水平（四级 / 六级 / 考研 / 雅思 / 托福）的难词标上**离线轻量中文小字注释**，支持点词查看词典与 AI 语境释义、一键连同原句收进生词本、SM-2 原句挖空间隔复习，以及跨书阅读时的「再遇见」点状下划线提醒。

---

## 核心闭环与特性

- **离线分级轻注释（Word Wise 式体验）**：内置裁剪自 ECDICT（MIT 许可）的 `4.17 MB` 本地 SQLite 词库（4.2 万核心词 + 3.4 万词形还原），低/中/高三档密度实时切换、同行防重叠排版、断网可用、点「我认识」即刻全书隐藏。
- **查词卡与生词记忆闭环**：300ms 内弹出离线词典释义，异步补齐当前句 AI 语境释义；收藏自动记录原句与书籍段落定位；每日按 **SM-2 算法**（凌晨 4 点换日）进行原句挖空闪卡复习；读新书再遇生词自动以琥珀色点状下划线提示并展示首次相遇原句。
- **多源导入与分级公版书单**：
  - 支持 **EPUB / TXT（自动识别 UTF-8 与 GBK）/ 学术论文 PDF（自动去页眉页脚、连字符拼合重排 + 原版 PDF 翻页缩放对照）**；
  - 支持 **Apple Vision 相机拍照与相册多图 OCR 导入**（联网自动 AI 清洗断行，断网自动回退原始 OCR 文本，支持追加页面）；
  - 内置 **12 本分级公版英文名著书单**（其中 3 本打包内置，首次打开 3 步引导后离线即读）。
- **工程与安全基线**：`Riverpod + go_router + drift` 分层架构，单文件 `<= 400` 行，颜色与排版严格通过设计令牌管理；CloudBase 代理内置 `X-Install-Id` + IP 每日限流、全局日预算熔断与服务端提示词 JSON 校验。

## 文档导航

- 完整产品与任务规划：[docs/PLAN.md](docs/PLAN.md)
- 系统分层与词注流水线架构：[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
- PDF 重排技术选型记录：[docs/decisions/pdf.md](docs/decisions/pdf.md)
- 大书与词注性能实测数据：[docs/perf.md](docs/perf.md)
- 服务端代理部署与验证：[server/proxy/README.md](server/proxy/README.md)
- 公版书单来源与许可说明：[assets/books/SOURCES.md](assets/books/SOURCES.md)
- 后续 2.1+ 想法池：[docs/IDEAS.md](docs/IDEAS.md)

## 快速开始

环境要求：Flutter `3.41.9`（见 `.fvmrc`）、Xcode、CocoaPods 及 iOS 模拟器或真机。

```bash
flutter pub get
flutter run -d ios
```

启用 AI 语境释义、按需段落翻译与 OCR 清洗时传入代理参数：

```bash
flutter run -d ios \
  --dart-define=DEEPSEEK_PROXY_URL=https://your-proxy.example.com \
  --dart-define=APP_SECRET=your-development-secret
```

运行静态检查与自动化测试套件：

```bash
flutter analyze
flutter test
```
