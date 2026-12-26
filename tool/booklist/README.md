# 内测书目

在仓库根目录执行。脚本用 Python 3.9 或更高版本和标准库。默认模式只读本地文件，不需要原始章节缓存、代理、AI 或账号。

```sh
python3 -B tool/booklist/build_booklist.py
flutter test --no-pub test/features/importer/pdf_scan_booklist_test.dart test/features/library/verified_catalog_test.dart
```

- 默认校验每本 EPUB 的目录、阅读顺序、节标题、正文、节数下限和词数下限。以文件重新计算 SHA-256、首末段摘要、四级词表参考值和试读开头，核对书目、来源表和 Dart 版本映射。Flutter 用同一套实际导入逻辑验证书架记录。
- 重建时 `--build` 读取三个已有校验值的 TXT 和 `artifacts/book_sources/<id>/*.xhtml`。可用 `--source-dir` 指向其他目录，或加 `--fetch` 从清单中固定的 GitHub 提交补齐缺失文件。每份正文都要与 Git 对象 ID 相符。下载受阻时保留现有内测包和清单，禁止用任意搜索结果替补。
- 上游源码版本见 [editions.json](editions.json)。更新一版需复核目录、正文、翻译者、授权地区与适用要求。固定的 EPUB 时间戳方便同一环境复现，压缩库改变仍可能导致文件摘要变化。更新前保留旧版对应关系，不能把仅书名相同的作品合并。
- 目前默认离线，未配置外部分发地址。只在受控测试时用编译参数 `LINGFER_CATALOG_BASE_URL` 指定带尾斜杠的 HTTPS 目录。长篇请求 `<id>.epub`，短篇继续离线，试读始终在本机。镜像必须提供与内置文件完全相同的字节。拒绝跳转、超长、截断和校验不符，取消后不写入书架。此开关用于验证下载流程，不会缩减安装包。
- [来源与分发状态](../../assets/books/SOURCES.md)随包保留。提供公开目录、上传商店和测试公开下载地址均不属于此脚本。
