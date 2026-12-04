# 语渡 Lingfer v2

语渡 Lingfer 是一款面向中国大学生（四六级、考研、雅思托福及论文原著阅读）的 iOS 英文原文阅读应用：在沉浸阅读英文原文时对超纲难词提供离线轻量注释，支持点词查看语境释义、收进生词本、SM-2 原句挖空间隔复习，以及跨书籍「再遇见」提醒。

## 运行方法

环境要求：Flutter `3.41.9`（见 `.fvmrc`）、Xcode 与 iOS 模拟器或真机。

```bash
flutter pub get
flutter run -d ios
```

如需接入 AI 语境释义、段落翻译与 OCR 文本清洗，在启动时传入代理配置：

```bash
flutter run -d ios \
  --dart-define=DEEPSEEK_PROXY_URL=https://your-proxy.example.com \
  --dart-define=APP_SECRET=your-development-secret
```

日常质量检查：

```bash
flutter analyze
flutter test
```

## 目录结构

```text
lib/
  main.dart               应用启动入口（ProviderScope）
  app/                    App 外壳、go_router 路由、设计令牌与三套主题、统一文案
  core/                   drift SQLite 数据库、AI 客户端与缓存、错误类型与工具函数
  features/
    library/              书架页（data / domain / ui）
    importer/             EPUB、TXT、PDF、拍照 OCR 统一解析入库
    reader/               阅读页、行间注释渲染、查词卡、进度、高亮与按需段落翻译
    lexicon/              分词、词形还原、ECDICT 查词与注释选择算法（纯 Dart）
    vocab/                生词本、SM-2 间隔复习与再遇见提示
    onboarding/           首次打开 3 步引导
    settings/             阅读等级、注释密度、主题字号与统计导出设置
  shared/widgets/         基于设计令牌的通用基础组件
tool/lexicon/             ECDICT 裁剪构建 lexicon.db 脚本
server/proxy/             CloudBase 服务端提示词与限流代理
test/                     与 lib/ 一一对应的单元与组件测试
```
