# 语渡 iOS 屏幕捕获补充事实（只读）

纠正初份能力审计里的一句：**`54ffd35` 的跨 App 屏幕捕获不是 iOS 16+。** 源码把 ScreenCaptureKit 捕获放在 `iOS 27.0` 可用性检查和 `canImport(ScreenCaptureKit)` 里面。iOS 16.0 / 16.2 出现在同一文件里，但是 Vision 语言检测和 Live Activity，不是 `SCStream`。

本文件不改仓库、不改 PR #1、不跑编译。Linux 上这次审计没有执行 `xcodebuild`，因此**不能**把 `54ffd35` 写成「已编译通过」。

基线仍是远端 PR head，与初包相同：

- SHA：`54ffd35e205e3e8fd7ad18e1310af13333487f1d`
- 分支：`cursor/fold-overlay-reading-c116`
- 提交时间：`2026-11-20 04:43:07 +0000`
- 该文件相对 `ca271a089845fe5ea849ebdbc6b6f06104692409` 无 diff（PR 未改 iOS）

公开文档（本次抓取，不是推测）：Apple《Capturing screen content on iOS》页眉为 **iOS 27.0+ / iPadOS 27.0+ / Mac Catalyst 27.0+ / Xcode 27.0+**。页面写系统 content-sharing picker，`present()` 做全屏、`presentForCurrentApplication()` 做应用内。背景模式写 `screen-capture` 与 `audio`。该页样本还要相机和「添加到照片」权限，因为样本会录文件进相册。页面**没有**把 ReplayKit Broadcast Upload 扩展写成 iOS 捕获的前提。没有该 target **不能**当成 27+ 路径不可行的证据。

https://developer.apple.com/documentation/screencapturekit/capturing-screen-content-on-ios

## 1. `LiveScreenCapture.swift`：import、条件编译、类

文件：`ios/Runner/LiveScreenCapture.swift`  
https://github.com/Wwang1119/lingfer/blob/54ffd35e205e3e8fd7ad18e1310af13333487f1d/ios/Runner/LiveScreenCapture.swift

文件头 import。`ScreenCaptureKit` 只有在编译 SDK 能 import 该模块时才进入编译单元：

```1:13:ios/Runner/LiveScreenCapture.swift
import AVFoundation
import AVKit
import Combine
import Flutter
import OSLog
#if canImport(ScreenCaptureKit)
import ScreenCaptureKit
#endif
import SwiftUI
import UIKit
import Vision

protocol LiveCaptureDriving: AnyObject { func stop() }
```

https://github.com/Wwang1119/lingfer/blob/54ffd35e205e3e8fd7ad18e1310af13333487f1d/ios/Runner/LiveScreenCapture.swift#L1-L13

`LiveReadingSession` 本身**没有** `@available(iOS 27)`。它始终参与编译。`supported` 才把「能否捕获」收成 27：

```189:194:ios/Runner/LiveScreenCapture.swift
var supported: Bool {
  #if canImport(ScreenCaptureKit)
  if #available(iOS 27.0, *) {return true}
  #endif
  return false
}
```

https://github.com/Wwang1119/lingfer/blob/54ffd35e205e3e8fd7ad18e1310af13333487f1d/ios/Runner/LiveScreenCapture.swift#L189-L194

`start()` 在能 import 时再查运行时 27.0；不能 import 时走 `#else`，不创建 picker：

```323:357:ios/Runner/LiveScreenCapture.swift
func start() {
  guard !running else {setPaused(false);return}
  guard !preparing else{return}
  #if canImport(ScreenCaptureKit)
  guard #available(iOS 27.0, *) else {message="实时读屏需要 iOS 27 或以上；当前系统可继续使用分享和截图阅读。";return}
  pipObservation=nil;pip=nil;pipStarting=false;pipStopRequested=false
  clearPreviewRequest()
  startupAttempt += 1;startupTime=ProcessInfo.processInfo.systemUptime
  captureAuthorized=false;receivedCaptureFrame=false
  sequence=0;previewStarts=0;pipStartsOutsideActive=0
  sourceReadyForPreview=false
  firstBodyKey="";firstBodyConfirmations=0
  startupLineCount=0;startupCharacterCount=0;startupOCRPasses=0;startupOCRErrorCode=0
  startupPiPErrorCode=0;startupCaptureErrorCode=0;startupAudioErrorCode=0;startupAudioResult=0
  lastBackgroundDiagnostics="";lastStartupDiagnosticsAt=0
  startupTaskAttempted=false
  presentation.select(presentationMode)
  message="请在系统面板选择共享整个屏幕。"
  preparing=true
  if preparingFloatingPreview {beginStartupTask();preparePreviewAudio()}
  // Request the activity while our UI is visible, before the system picker
  // takes focus. Cancellation tears it down; it never authorizes capture.
  if #available(iOS 16.2, *),presentationMode == .island {
    let waiting=ReadingActivityAttributes.ContentState.preview(paused:false,mode:model.readingMode,count:0,terms:[],status:"等待系统屏幕共享授权")
    activityMessage=ReadingActivityManager.shared.start(waiting) ?? "长按灵动岛可翻页、暂停或停止；通知中心也可操作。"
    activityActive=ReadingActivityManager.shared.active
  }
  let capture=SystemScreenCapture(session:self)
  driver=capture
  recordStartupDiagnostics("picker-present",force:true)
  capture.present()
  #else
  message="系统读屏需要在 iOS 27 或以上的 iPhone 真机开启；模拟器可验证分享和截图阅读。"
  #endif
}
```

https://github.com/Wwang1119/lingfer/blob/54ffd35e205e3e8fd7ad18e1310af13333487f1d/ios/Runner/LiveScreenCapture.swift#L323-L356

同一文件里其它 `@available` / `#available`，**不要**当成捕获系统版本：

| 行 | 标记 | 旁边的符号 |
| --- | --- | --- |
| 345、368、443、737、743、848、936 | iOS 16.2 | `ReadingActivityManager` / `ReadingActivityAttributes` |
| 495 | iOS 16.0 | `request.automaticallyDetectsLanguage`（Vision） |
| 789、806 | iOS 27.0 | `AVAudioSession.deactivate` / `activate` 异步形式，不是 `SCStream` |
| 955、979 | iOS 17.4 | `previewLayer.isReadyForDisplay` |
| 1096、1104、1122、1300 | iOS 17.0 | `sampleBufferRenderer` 的 enqueue/flush |

画中画扩展在 `#endif` **之后**，没有包在 iOS 27 里：

```1379:1379:ios/Runner/LiveScreenCapture.swift
extension LiveReadingSession:AVPictureInPictureSampleBufferPlaybackDelegate,AVPictureInPictureControllerDelegate {
```

https://github.com/Wwang1119/lingfer/blob/54ffd35e205e3e8fd7ad18e1310af13333487f1d/ios/Runner/LiveScreenCapture.swift#L1379

初包把捕获说成 iOS 16+，是把这些 PiP / Activity / Vision 分支和 `SCStream` 混在一起了。16.2 不是这条捕获路径的门槛。

## 2. Picker 与 `startCapture`（仅 27 类）

类声明同时有编译期 import 和运行时 27：

```1324:1337:ios/Runner/LiveScreenCapture.swift
#if canImport(ScreenCaptureKit)
@available(iOS 27.0, *)
private final class SystemScreenCapture:NSObject,LiveCaptureDriving,SCContentSharingPickerObserver,SCStreamOutput,SCStreamDelegate {
  func present() {
    let picker=SCContentSharingPicker.shared
    guard picker.isAvailable else {session?.cancelPreparation(message:"系统读屏当前不可用，请稍后重试。");return}
    var config=SCContentSharingPickerConfiguration();config.showsMicrophoneControl=false
    picker.defaultConfiguration=config;picker.add(self);picker.isActive=true;picker.present()
  }
```

https://github.com/Wwang1119/lingfer/blob/54ffd35e205e3e8fd7ad18e1310af13333487f1d/ios/Runner/LiveScreenCapture.swift#L1324-L1337

配置事实：只关了麦克风按钮。没有 `showsCameraControl`。调用的是 `present()`，不是 `presentForCurrentApplication()`。文案是「请在系统面板选择共享整个屏幕。」（第 340 行）。这与 Apple 样本里「全屏用 `present()`」同形。本审计没有在设备上看到该面板。

回调：

```1338:1377:ios/Runner/LiveScreenCapture.swift
func contentSharingPicker(_ picker:SCContentSharingPicker,didCancelFor stream:SCStream?) {
  DispatchQueue.main.async { [weak self] in
    guard let self,!self.stopped,self.session?.preparing == true else{return}
    self.session?.cancelPreparation()
  }
}
func contentSharingPickerStartDidFailWithError(_ error:Error) {
  DispatchQueue.main.async { [weak self] in
    guard let self,!self.stopped else{return}
    self.session?.captureFailed(error)
  }
}
func contentSharingPicker(_ picker:SCContentSharingPicker,didUpdateWith filter:SCContentFilter,for stream:SCStream?) {
  DispatchQueue.main.async { [weak self] in self?.startCapture(with:filter) }
}
private func startCapture(with filter:SCContentFilter) {
  guard !stopped else {return}
  session?.didAuthorizeCapture()
  if let current=self.stream {current.stopCapture(completionHandler:nil)}
  let config=SCStreamConfiguration();config.width=1080
  config.height=Int(1080*max(1,filter.contentRect.height)/max(1,filter.contentRect.width))
  let next=SCStream(filter:filter,configuration:config,delegate:self)
  do {try next.addStreamOutput(self,type:.screen,sampleHandlerQueue:sampleQueue)} catch {session?.captureFailed(error);return}
  self.stream=next
  next.startCapture { [weak self] error in DispatchQueue.main.async {
    guard let self,!self.stopped,self.stream === next else {next.stopCapture(completionHandler:nil);return}
    if let error {self.session?.captureFailed(error)} else {self.session?.didStart()}
  }}
}
func stream(_ stream:SCStream,didOutputSampleBuffer sampleBuffer:CMSampleBuffer,of type:SCStreamOutputType) {
  guard type == .screen else{return}
  session?.receive(sampleBuffer) { [weak self] in
    guard let self else{return false}
    return !self.stopped && self.stream === stream
  }
}
func stream(_ stream:SCStream,didStopWithError error:Error) {DispatchQueue.main.async {if !self.stopped,self.stream === stream {self.session?.captureFailed(error)}}}
func stop() {stopped=true;SCContentSharingPicker.shared.remove(self);SCContentSharingPicker.shared.isActive=false;stream?.stopCapture(completionHandler:nil);stream=nil}
}
#endif
```

https://github.com/Wwang1119/lingfer/blob/54ffd35e205e3e8fd7ad18e1310af13333487f1d/ios/Runner/LiveScreenCapture.swift#L1338-L1366

`stop()` 是第 1375 行。类与条件编译在第 1376–1377 行结束。

没有把麦克风 output 加到 `SCStream` 上。`filter.isMicrophoneEnabled` 未被读取。

## 3. 谁调用、版本保护停在哪

Flutter `start` **不**查 iOS 版本。iOS 上 `supportsLiveCapture` 恒为 true：

```14:16:lib/features/companion/screen_reader_bridge.dart
bool get supported => Platform.isAndroid;
bool get supportsLiveCapture => supported || Platform.isIOS;
bool get hasNativeCompanion => Platform.isAndroid || Platform.isIOS;
```

https://github.com/Wwang1119/lingfer/blob/54ffd35e205e3e8fd7ad18e1310af13333487f1d/lib/features/companion/screen_reader_bridge.dart#L14-L16

原生插件的 `"start"` 只 `open` 准备页并立刻 `result(true)`，没有 `#available`：

```28:32:ios/Runner/ShareStatePlugin.swift
case "start":
  guard let presenter=... else {result(false);return}
  LiveReadingSession.shared.open(from:top);result(true)
```

https://github.com/Wwang1119/lingfer/blob/54ffd35e205e3e8fd7ad18e1310af13333487f1d/ios/Runner/ShareStatePlugin.swift#L28-L32

真正的 27 检查在用户按下「开启系统读屏」之后。按钮在第 1474、1512、1521 行调用 `session.start()`。

因此：

- Dart 层：任意 iOS 都算 `supportsLiveCapture`。这不是 27 保护。
- 原生 `status()["supported"]`：模块可 import 且运行时 ≥ 27 才为 true（第 189–198 行）。Flutter 这个 getter 不读该字段。
- `start()` 捕获：有 27 运行时保护，且整段 picker 代码还可被 `canImport` 整段排除。
- 缺的不是「完全没有版本保护」，而是 **Flutter 入口没有 27 保护**。捕获类和 `LiveReadingSession.start()` 有。

## 4. 工程：谁编译这份文件、部署版本、链接

`LiveScreenCapture.swift` 在 Runner 的 Sources 里：

- 文件引用 `9670E8AA8EE2EF4BA6A0E939`，`project.pbxproj` 第 139 行
- Sources 构建文件 `75D77F08065F10563403AD57`，第 698 行

工程级 `PBXProject "Runner"`（`97C146E91CF9000F007C117D`）的 Debug `97C147031`、Release `97C147041`、Profile `249021D3217E4FDB00AE95B9` 都写 **15.5**。Debug 原文：

```1064:1067:ios/Runner.xcodeproj/project.pbxproj
IPHONEOS_DEPLOYMENT_TARGET = 15.5;
MTL_ENABLE_DEBUG_INFO = YES;
ONLY_ACTIVE_ARCH = YES;
SDKROOT = iphoneos;
```

https://github.com/Wwang1119/lingfer/blob/54ffd35e205e3e8fd7ad18e1310af13333487f1d/ios/Runner.xcodeproj/project.pbxproj#L1064-L1067

同一工程级 Release 在第 1114 行、Profile 在第 864 行，都是 `IPHONEOS_DEPLOYMENT_TARGET = 15.5`，`SDKROOT = iphoneos`。

Runner 目标（`97C147051CF9000F007C117D`）的 Debug `97C147061`、Release `97C147071`、Profile `249021D4217E4FDB00AE95B9` **不写** `IPHONEOS_DEPLOYMENT_TARGET`，因此落在工程级 15.5。这三个配置的 `baseConfigurationReference` 分别是 `Flutter/Debug.xcconfig`、`Release.xcconfig`、`Profile.xcconfig`。这三份已提交 xcconfig 只 `#include` Pods 与 `Generated.xcconfig`，自己没有 deployment target。本检出没有 `ios/Flutter/Generated.xcconfig`，所以这里看不到 Flutter 生成文件是否再改最低系统。

同文件里写明部署版本的其它目标：LingferShare Debug/Release/Profile 为 15.5（第 790、1202、1257 行）；RunnerUITests 为 15.5（第 812、988、1005 行）；LingferActivity 为 17.0（第 915、1229、1284 行）。RunnerTests 的三个配置不写该键。这些目标都不编译 `SystemScreenCapture`。

Runner 三个配置用弱链接，只在 iphoneos SDK 上：

```1144:1148:ios/Runner.xcodeproj/project.pbxproj
"OTHER_LDFLAGS[sdk=iphoneos*]" = (
  "$(inherited)",
  "-weak_framework",
  ScreenCaptureKit,
);
```

同样的 `OTHER_LDFLAGS` 在 Release 第 1177–1181 行、Profile 第 892–896 行。框架文件引用第 166 行，`sourceTree = SDKROOT`。

其它目标：LingferShare 与 RunnerUITests 的 target 级部署版本是 15.5；LingferActivity 是 17.0。它们不编译 `SystemScreenCapture`。`SWIFT_VERSION = 5.0`。没有 `SWIFT_ACTIVE_COMPILATION_CONDITIONS` 把 ScreenCaptureKit 排除出 Runner。

这表示源码打算：App 最低仍标 15.5，ScreenCaptureKit 弱链接，捕获类型放在 27 可用性后面。**这不是**「部署版本已经改成 27」。也**不是**「这段 API 在 15.5 SDK 上一定编得过」。`canImport` 的结果取决于当时的 Xcode SDK。本机是 Linux，没有执行编译，不能知道某个 Xcode 27 或更早的 SDK 会走进 `#if` 还是 `#else`。

## 5. Info.plist 与 capability

`ios/Runner/Info.plist` 有：

- `NSCameraUsageDescription`（第 83–84 行）
- `NSPhotoLibraryUsageDescription`（第 85–86 行）
- `UIBackgroundModes`：`screen-capture`、`audio`（第 89–93 行）
- `NSSupportsLiveActivities` = true（第 5–6 行）

https://github.com/Wwang1119/lingfer/blob/54ffd35e205e3e8fd7ad18e1310af13333487f1d/ios/Runner/Info.plist#L83-L93

同一 plist **没有** `NSScreenCaptureUsageDescription` 这个键。全仓 `NSScreenCaptureUsageDescription` 无匹配。Apple 上面那页抓取正文没有把这个键列为捕获样本的必填项；它写的是样本自己的相机和添加到照片。缺这个键是事实。本审计不把它升格成「因此 27 路径非法」。

`Runner/Runner.entitlements` 只有 `com.apple.security.application-groups` = `group.com.wang.yudu`。没有屏幕捕获专用 entitlement 键。

https://github.com/Wwang1119/lingfer/blob/54ffd35e205e3e8fd7ad18e1310af13333487f1d/ios/Runner/Runner.entitlements

背景模式 `screen-capture` + `audio` 与 Apple 该页对「离开前台仍继续流」的说明同名。语渡是否因此在真机后台仍有帧，本次没有测。

## 6. 这个 SHA 的编译证据

- 本审计未运行 `xcodebuild`、未打开模拟器、未安装到 iPhone。
- 仓库 `docs/` 里有「iPhone 18 Pro / iOS 27.2 模拟器构建」一类句子（例如 `docs/LIVE_READING_2_1.md`、`docs/REBUILD.md`）。那些句子**没有**把 git SHA 写成 `54ffd35`。不能把它们当成这个 SHA 的编译通过记录。
- `docs/` 里的真机秒数同样不是本审计的结果。

## 7. 纠正后的结论

当前源码是一条**写好的 iOS 27 分支**，不是一段被条件编译删掉的空壳，也不是 iOS 16 捕获：

1. `SystemScreenCapture`、`present()`、`SCStream.startCapture` 都在 `#if canImport(ScreenCaptureKit)` 且 `@available(iOS 27.0, *)` 内。
2. `LiveReadingSession.start()` 在该 import 成立时还有运行时 `iOS 27.0` 守卫；不成立时编译进另一句「需要 iOS 27」提示，不调用 picker。
3. Flutter 仍把所有 iOS 都标成 `supportsLiveCapture`。版本保护不在 Dart。
4. Runner 部署目标是 **15.5**，ScreenCaptureKit **弱链接**。这允许旧系统装包，不表示捕获 API 从 15.5 或 16 可用。
5. 没有 ReplayKit target 与这条 27 路径是否可行无关。Apple 该页描述的就是 picker + `SCStream`，语渡调用的是 `present()` 和 `.screen` 输出。
6. 能否在某台 Xcode 27 上编过、能否在 iOS 27 设备上弹出选择器并收到帧：**此 SHA 在本次审计中没有编译证据，真机未知。**
