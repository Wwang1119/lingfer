# Android PDF 本机回归

先用项目的 Gradle wrapper 构建一次 Android，保留 Gradle 发行版、Android SDK 和 PDFBox 缓存。设置 `JAVA_HOME` 指向 JDK 17，然后在项目根目录运行 `sh tool/android_pdf_parity/run.sh`。脚本从应用的 Gradle 声明读取 PDFBox 版本，只用已缓存的 AAR 和 SDK。

- 生成 101 张物理页，其中首尾及中间共 5 页没有内容流。逐页核对一次遍历后的原文与页号。
- 另写入并重开带裁切框的 PDF。四种页面旋转下，按已知绘制坐标检查单词、标点、边界框和越界裁切。额外一页文字方向与页面旋转不同，验证侧排文字仍能落到原有位置。
- 对 2,500 个不同尺寸和位置的单词框逐个比较词注上方可用空间与穷举结果。另测超大、超长和无效渲染尺寸。

`host/` 仅用于本机 JVM 测试，提供读取 AAR 自带字体与编码表、路径剪裁、坐标和日志的最小接口，不进入 APK。文字提取和词框计算使用应用代码及实际 PDFBox Android 包。系统 PdfRenderer 的实际渲染落点、ML Kit、手势与分享仍须在 Android 设备上核对。iOS 对应的 PDFKit 回归见 `sh tool/ios_pdfkit_parity/run.sh`。
