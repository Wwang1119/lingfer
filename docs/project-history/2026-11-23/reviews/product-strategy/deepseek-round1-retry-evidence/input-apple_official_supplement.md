# Apple ScreenCaptureKit 逐组件补核（执行者官方核验，非DS意见）

采集日期2026-11-23，Macau UTC+8。重要：本补充在唯一DS请求已发出之后完成，**没有加入该请求**，不得冒称DS看过。发送时已提供picker27+与不得外推完整能力/16兼容的纠错。本补充进一步找到实际iOS完整示例，直接供协调方审阅；不追加付费请求。

## 1. Framework，不仅一个picker
官方：https://developer.apple.com/documentation/screencapturekit
当前availability：iOS27+ / iPadOS27+；macOS12.3+；Mac Catalyst18.2+。
> “Use ScreenCaptureKit to capture high-performance video and audio across iOS, iPadOS, macOS, tvOS, and visionOS.”
> “ScreenCaptureKit replaces ReplayKit for screen streaming and mirroring. A broadcast extension is no longer necessary.”
> “Request screen recording permission from the person before capturing content.”
页面要求相应后台模式，以及NSScreenCaptureUsageDescription用途描述。API官方文档并非仅Mac。

## 2. SCStream独立availability
官方：https://developer.apple.com/documentation/screencapturekit/scstream
当前availability：iOS27+ / iPadOS27+ / macOS12.3+ / Mac Catalyst18.2+。
> “Use a stream to capture video of screen content like apps and windows.”
与picker本身是分开的流对象；源filter/config/屏幕输出/开始完成回调均须正确实现。

## 3. 官方iOS完整捕获示例（证据强于仅存在picker）
官方：https://developer.apple.com/documentation/screencapturekit/capturing-screen-content-on-ios
当前标记iOS27+、iPadOS27+、Xcode27+。
> “This sample requires a device running iOS 27 or later.”
> “choose between capturing the entire display or content from within the sample”
> “screen-capture in UIBackgroundModes, so the stream survives backgrounding for full-display capture.”

此页明确给两路径：full-display调用 `picker.present()`；in-app调用 `presentForCurrentApplication()`，后者限制到本App所属窗口/图层。选到filter后构建SCStream，添加.screen输出，再 `startCapture()`。因此不能笼统说“第三方iOS绝无跨App屏幕流路径”，27+当前文档给出了用户主动选择的整屏+后台流路径。

但该示例仍不证明：任意第三方App的所有受保护像素都可捕获；App获得跨App触摸监听/注入/原文坐标互动层；项目当前SDK/构建在iOS16兼容；项目已有真机通过；27已正式发行。`audio`模式在示例里为麦克风tap服务，不能倒推出只做OCR也必须开麦或可以滥用音频保活。示例camera overlay仅in-app，full-display不支持该相机overlay，不是通用翻译悬浮层。

## 4. SCContentFilter
官方：https://developer.apple.com/documentation/screencapturekit/sccontentfilter
> “Retrieve the displays, apps, and windows that your app can capture from an instance of SCShareableContent”
主页面抓取未展示availability行，但本次保存的该类独立DocC metadata明确列iOS27+/iPadOS27+/macOS12.3+/Mac Catalyst18.2+。具体initializer仍须分别核对。它定义可捕获范围过滤，不自动赋予所有窗口权限。

## 当前代码仍需看到的原文
LiveScreenCapture.swift完整编译guard、每个符号的availability gate、picker模式、observer/cancel/error、SCStream开始/停止/resize、Info.plist/entitlements/SDK/deployment target。当前审计仅摘录SCStream片段与“iOS16+编译分支”，不足以证明可在16部署。
