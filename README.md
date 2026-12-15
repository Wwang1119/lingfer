# 语渡 Lingfer

语渡是一款用 Flutter 开发的多语言阅读应用，支持本地书籍和资料、原句词卡、生词复习，以及 Android 和 iOS 各自的随屏阅读入口。

国区 App Store 公开版目前为 **1.2.9**。重构后的客户端在 [v2 开发分支](https://github.com/Wwang1119/lingfer/tree/v2)，发版顺序、备案进度、商店与运维清单见[发布与维护](docs/release/README.md)。

## 从这里开始

从[文档索引](docs/README.md)查发布、架构、开发和历史验收。

| 要找什么 | 从哪里开始 |
| --- | --- |
| 安装现有公开版 | [中国大陆 App Store](https://apps.apple.com/cn/app/%E8%AF%AD%E6%B8%A1/id6760685092) |
| 给下一轮开发选任务 | [产品与开发路线图](docs/roadmap/README.md) |
| 下一版做到哪一步 | [发布与维护清单](docs/release/README.md) |
| 服务器、邮件和备案进度 | [后台部署与备案](docs/operations/README.md) |
| 在本机运行或继续开发 | [开发指南](docs/development/README.md) · [v2 开发分支](https://github.com/Wwang1119/lingfer/tree/v2) |
| 理解数据流和各组件 | [项目架构](docs/architecture/README.md) |
| 查以前的测试、截图或方案 | [历史资料](docs/archive/README.md) |
| 查阅隐私政策 | [仓库中的隐私政策](privacy_policy.html) |

## 当前功能

- Android：用户授权的实时屏幕读取、原词旁玻璃译义框、点击详解、暂停／继续、长按停止。
- iOS：支持系统画中画、灵动岛及原生系统分享扩展。分享扩展可接收 Safari 选中文字或可见正文，以及其他 App 分享的文字和截图。
- 两端：10 种语言选项、源语言自动识别、英语相关方向七档考试范围、非英语基础／进阶／高阶参考分级。英语→中文基础释义使用 11,441 条离线词表，其他方向联网翻译。
- 新版阅读／生词本／设置采用温白纸面和墨蓝操作色；原词标注和详解使用玻璃材质。
- 支持导入本地 `TXT / EPUB / PDF / DOCX` 文件并加入书架。
- 支持从 `文件 / 照片 / 相机` 三个入口添加内容。
- 支持图片 OCR 与拍照扫描，识别后的文本可直接长按学习。
- 支持 `TXT / EPUB / DOCX` 文本阅读，以及 `PDF` 原样渲染阅读。
- 支持长按选词、整段翻译、核心生词提取，并通过 Apple Glass 风格浮层展示。
- 支持多档词汇难度切换，例如四级、六级、考研、雅思、托福等。
- 支持中英学习模式切换、主题切换、字号调节、书签与高亮标记。
- 支持阅读进度记忆、本地缓存，以及删除书籍时同步清理缓存。
- 本地资料入口保留在新版主页；原有读书器继续兼容旧数据。

## 技术栈

- Flutter 3 / Dart 3
- `epubx`：EPUB 解析
- `syncfusion_flutter_pdfviewer`：PDF 阅读
- `docx_to_text`：DOCX 文本提取
- 原生 ML Kit：Android 图片与随屏 OCR
- Apple Vision：iOS OCR
- `shared_preferences`：进度、书签、缓存状态持久化
- `path_provider`：导入文件与缓存目录管理
- `http`：AI 代理请求

## 运行前准备

1. 安装 Flutter SDK，并确保 `flutter doctor` 基本通过。
2. 如需启用 AI 功能，请准备代理服务地址与应用密钥。
3. iOS/macOS 首次运行前，建议执行一次 CocoaPods 安装。

## 本地运行

### 安装依赖

```bash
flutter pub get
```

### 安装 iOS Pods

```bash
cd ios
pod install
cd ..
```

### 运行 iOS 模拟器

```bash
open -a Simulator
flutter run -d <模拟器设备ID> --dart-define-from-file=config/runtime.json
```

### 运行 macOS 桌面版

```bash
flutter run -d macos \
  --dart-define=DEEPSEEK_PROXY_URL=https://你的代理地址 \
  --dart-define=APP_SECRET=你的应用暗号
```

## 使用方法

### 添加内容

- Android 主页点「开启随屏阅读」，按系统提示选择要共享的应用，例如正在预览 PDF 的微信。点悬浮球可打开菜单，暂停、继续或重新识别当前页；长按悬浮球可停止共享。
- iOS 可从系统分享菜单进入语渡，或在主页点“选择截图”；点击原图上的译义或下划线查看详解。
- 主页“换一种方式读”提供粘贴文字、拍照识别、导入资料三个入口。
- 导入的 TXT / EPUB / PDF / DOCX 以及旧版资料，继续保存在主页“接着读”的本地书架中。

### 阅读与学习

- 点击书架中的书籍卡片进入阅读页。
- 新版词卡提供离线释义、原句、收藏、熟词排除和按需语境讲解；收藏集中在“生词”页。
- 长按正文或 PDF 文本，可触发翻译 / 生词提取面板。
- 阅读页可切换词汇难度、语言模式、主题、字号与排版方式。
- 可添加书签与高亮，方便后续复习与回看。

### 删除书籍

- 在书架中长按书籍卡片。
- 点击“删除本书”后，会同步清理书架记录、阅读进度与翻译缓存。

## 资源目录约定

```text
assets/
  books/       预置书籍
  covers/      封面图
  branding/    图标、启动图等品牌素材
```

## AI 配置说明

模型 API key 只保存在服务器。客户端通过未纳入版本管理的 `config/runtime.json` 注入以下连接参数，格式参考 `config/runtime.example.json`：

- `DEEPSEEK_PROXY_URL`
- `APP_SECRET`

如果未传入，识别、分级筛词、基础释义和收藏仍可使用；AI 讲解会提示尚未连接。客户端访问令牌随应用分发，不等同于用户账号鉴权；公开运营前应结合用户体系与限流控制模型用量。

## 目录结构

| 目录或文件 | 内容 |
| --- | --- |
| [lib/](lib/) | Flutter 客户端，`lib/main.dart` 是入口，`lib/features/` 按功能组织 |
| [ios/](ios/) · [android/](android/) | iPhone、iPad 和 Android 的原生工程、权限、签名与平台能力 |
| `macos/` · `windows/` · `linux/` · `web/` | Flutter 的其他平台工程，公开渠道见发版清单 |
| [assets/](assets/) | 内置阅读素材、词表、字体和图标，随应用打包 |
| [cloudbase/](cloudbase/) | 默认分支的腾讯云 AI 代理代码，v2 代理在对应分支的 `server/proxy/` |
| [config/](config/) | 开发配置示例，运行环境配置按部署说明准备 |
| [test/](test/) | 测试用例及测试夹具 |
| [scripts/](scripts/) · [tool/](tool/) | 素材加工、原生检查脚本与打包发布工具 |
| [docs/](docs/README.md) | 发版、运维、架构、开发和历史材料 |
| [pubspec.yaml](pubspec.yaml) | Flutter 依赖、版本和资源登记 |

<details>
<summary>旧版内测与交接记录</summary>

Android 完整内测应用以 `lib/main.dart` 启动，包名为 `com.wang.lingfer`，桌面名称为「语渡」。2.1.6（27）首次随屏阅读默认自动识别原文并译成中文，已有语言偏好会保留。使用「对照阅读」共享微信 PDF 时，首次读到正文便打开当前屏的对照卡；在「阅读方式」里点「对照阅读」也可打开。每段先显示译文，原文紧随其后，长段也能直接开始读。点悬浮球即可看到「翻译语言」和「阅读方式」。要把中文译成英语，在「翻译语言」里点「译文」选「英语」。译卡打开时可以拖动悬浮球，把译卡移到另一侧。在允许截屏的预览页可用悬浮菜单读当前段落。点系统「用其他应用打开」或「分享」并选择语渡，可把 PDF 存进本地资料。在文字版 PDF 右上点「本页对照」可读当前页的逐段译文，点「原版」回到同一页。长按英文后点「看中文」可单独打开译卡，滑动原页时仍可对照；「复制」只复制所选原文。首页「试读 PDF」可用《The Small Repair》体验。

Fold5 合屏触发系统锁屏时，Android 会结束共享。回到语渡可从「上次阅读」查看已有译文，点「继续随屏阅读」重新授权。微信打开方式、实际滚动与折叠记录见 [Fold5 阅读验证](docs/archive/verification/LIVE_READING_2_1.md)。

iPhone 的首次画中画排查基线为 TestFlight **2.1.1（15）**。复现步骤、诊断入口和验收条件见 [iOS 首次浮窗交接](docs/archive/verification/ios-pip-handoff.md)。

</details>

## 说明

- 2.0 时期的 iOS 仅提供分享与截图阅读；当前 iOS 27 及以上已接入用户授权的随屏阅读、系统画中画与实时活动。（15）的首次自动浮窗问题见上方交接。
- iOS 真机与 App Store 签名前，需要在原开发者团队为主 App 和分享扩展启用同一个 App Group。
- 若准备上架，请同步检查隐私政策、权限文案、签名、图标与启动图配置。

仓库尚未选择开源许可证，第三方依赖与素材沿用各自许可。
