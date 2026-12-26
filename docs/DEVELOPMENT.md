# 语渡 Lingfer 开发说明

本页适用于 2.7.1+45 工作分支。接手先看[双端检查点](checkpoint-2026-12-26.md)，按记录区分自动化测试、已构建版本和待验项目。

## 本地环境

本次使用 Flutter 3.41.9、Dart 3.11.5、JDK 17、Android SDK、Xcode 27.2、CocoaPods、Node 24 和 Python 3.13。依赖见 [pubspec.yaml](../pubspec.yaml) 和 [pubspec.lock](../pubspec.lock)。在仓库根目录执行以下命令。

```sh
flutter doctor
flutter pub get
flutter analyze --no-pub
dart tool/source_limits.dart
flutter test --no-pub --concurrency=2
git diff --check
```

iOS 插件或原生依赖有变更时，再进入 `ios` 执行 `pod install`。本地使用模拟器可指定 `flutter run -d <模拟器编号>`。不要用唯一的真实书库做迁移测试。更多服务端、离线书目、词典、原生组件和联调命令见[检查点](checkpoint-2026-12-26.md)。

## 代码入口

| 范围 | 目录 |
| --- | --- |
| 启动、偏好、主题、文案 | [应用层](../lib/app) |
| 书架、精选原著、旧文件找回 | [书架](../lib/features/library) |
| 导入、迁移、扫描 | [导入](../lib/features/importer) |
| 阅读位置、排版、PDF、词卡与论文 | [阅读](../lib/features/reader) · [论文导读](../lib/features/paper_guide) |
| 词库、学习档案与复习 | [词库](../lib/features/lexicon) · [生词本](../lib/features/vocab) |
| SQLite、网络、AI 缓存与授权 | [核心模块](../lib/core) · [AI 代理](../server/proxy/README.md) |
| 账号与学习同步 | [客户端账号](../lib/features/auth) · [同步](../lib/features/learning_sync) · [账号服务](../server/auth/README.md) |
| 平台桥接 | [Android](../android/app/src) · [iOS](../ios/Runner) |

## 候选构建

统一从 [mobile_build.py](../tool/mobile_build.py) 进入，先核对干净工作树、同一提交及磁盘空间。以下离线流程使用空客户端配置，不访问模型或账号服务。依赖下载可能需要网络。候选包默认不签名，不上传。

```sh
(
  set -eu
  config=$(mktemp)
  trap 'rm -f "$config"' EXIT
  printf '{}\n' > "$config"
  export EXPECT_ONLINE_AI=false
  python3 -B tool/mobile_build.py check --mode candidate --config "$config"
  python3 -B tool/mobile_build.py android --mode candidate --config "$config"
  python3 -B tool/mobile_build.py ios --mode candidate --config "$config"
)
```

Android 候选包只构建 arm64，默认含拉丁、中、日文识别。仅拉丁对照包可加 `--latin-ocr-only`。需要兼容旧调试签名时先核对签名和测试机，平时不用 `--legacy-android`。iOS 使用无签名设备构建。核对 `artifacts/mobile/` 中两份摘要的版本、提交和开关。不能把无签名产物当作可安装的发布包。

## 联网与隐私

联网候选使用仓库外的客户端 JSON 文件，明确传入 `--config`。也可以只提供下表中的同名环境变量。不要把 .env 当作自动配置。修改编译期值后重新构建。

| 字段 | 使用边界 |
| --- | --- |
| `DEEPSEEK_PROXY_URL`、`APP_SECRET` | 成对提供。使用受支持的 HTTPS 代理和独立的客户端令牌。令牌会进入包内，模型密钥只能保留在服务端 |
| `AUTH_BASE_URL` | 账号服务 HTTPS 根地址，留空隐藏账号服务 |
| `LINGFER_LEARNING_SYNC` | 仅内部候选，默认关闭。还需要服务端开关及用户授权 |
| `LINGFER_CATALOG_BASE_URL` | 仅内部候选的 HTTPS 书目镜像目录，以斜杠结尾 |
| `LINGFER_DEV_CHANNEL` | 调试工具，仅开发用途，正式构建禁用 |

保留服务端限流和校验。勿提交运行配置、签名、个人文件、邮件地址、数据库快照、原始日志或带凭据的构建参数。生产环境变更、商店签名与上传需单独安排。
