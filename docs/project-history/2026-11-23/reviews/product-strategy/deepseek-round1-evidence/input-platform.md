# 语渡 iOS / Android 核心功能独立评审：平台反证证据包

- 采集日期：2026-11-23，Asia/Macau（UTC+8）。用途：未来统一源码包到齐后的**一次**官方 DeepSeek 评审输入，不是产品定案。
- 本轮：只读取官方公开文档；未调用 DeepSeek 或其他付费生成模型，未读取密钥，未读取/修改仓库，未联系任何人，未开展设备测试。没有使用旧代码推断现实现状。未重复竞品研究；竞品材料等待协调方。
- 标签：**F=文档支持的事实**；**H=待证假设/解释**；**T=需设备/构建实测**。文档能力 ≠ 当前代码具备 ≠ 用户体验可接受 ≠ 商店批准。
- 公开网页可能含新 SDK/预览内容；版本数字仅表示本次文档显示，不表示已正式发布。特别是 Apple 当前 ReplayKit / ScreenCaptureKit 页面出现 iOS 27 标记，须结合项目 SDK 与实机 OS 再核对。
- `sources/manifest.json` 保存官方快照 URL、SHA-256；`sources/*.txt` 为提取文本/Apple 官方 DocC JSON，不是源代码。下面引句均为短原文；省略部分用分段引句而非自行补字。最初抓取的 `apple-touch.txt` 仅是脚本壳，不作为证据；采用当前 responder 文档 I02。

## 1. 十项反证检查（先证伪，再谈优先级）

### C01 Android：不可选字 ≠ 已能取到完整文字；观察手势 ≠ 可把原手势交还另一 App

**F / A01** `FLAG_NOT_TOUCHABLE`（API 1；Android 12/API 31 起透传另有安全条件）：
> “Window flag: this window can never receive touch events.”

**F / A01** `FLAG_NOT_TOUCH_MODAL`（API 1）：
> “allow any pointer events outside of the window to be sent to the windows behind it.”

URL：https://developer.android.com/reference/android/view/WindowManager.LayoutParams#FLAG_NOT_TOUCHABLE ；https://developer.android.com/reference/android/view/WindowManager.LayoutParams#FLAG_NOT_TOUCH_MODAL

**解释边界**：前者不能同时作为该窗口获取触摸的凭据；后者说的是窗口**外部**，不能用来证明全屏透明窗口内部先识别长按后无损透传。`ViewGroup.onInterceptTouchEvent` 是同一视图树机制，不是跨 App 窗口转交保证。

**F / A02** 同树拦截：
> “the child view that was previously handling touch events receives an ACTION_CANCEL”

URL：https://developer.android.com/develop/ui/views/touch-and-input/gestures/viewgroup （Handling touch events / interception；本段不是跨窗口 API）。

**H** 用户长按既选中 OCR 字，又不影响底层滚动/点击的契约尚未证明。**T** 用独立测试宿主记录 DOWN/MOVE/UP/CANCEL，与浮层日志关联；覆盖轻点、长按、滚动、双指、取消、手指离开浮层、系统返回。不能仅凭浮层“看起来透明”判成功。不可选字页面还须分：原生节点有文本、WebView、Canvas/图片、扫描 PDF；节点缺字不是 OCR 一定成功的证据。

### C02 Android：悬浮窗权限和触摸穿透是两道门，不能承诺“覆盖任何 App”

**F / A01** `TYPE_APPLICATION_OVERLAY`（API 26）：
> “but below critical system windows like the status bar or IME.”
> “The system may change the position, size, or visibility of these windows at anytime”
> “Requires Manifest.permission.SYSTEM_ALERT_WINDOW permission.”

URL：https://developer.android.com/reference/android/view/WindowManager.LayoutParams#TYPE_APPLICATION_OVERLAY

**F / A01** Android S 起穿过 NOT_TOUCHABLE 窗口的事件，仅在列明条件满足时才送达下层；应用 overlay 不属于 trusted window。条件包括同 UID、受信窗口、不可见、`LayoutParams.alpha == 0`，以及满足遮挡不透明度限制的单/多 overlay；文档值 0.8，建议从 `InputManager.getMaximumObscuringOpacityForTouch()` 查询。多层值为 `1 - ∏(1-alpha_i)`，不是只看单层。
> “If none of these cases hold, the touch will not be delivered”

**F / A03** Android 12 起宿主可拒绝应用浮层：
> “your app can opt-out of having application overlays drawn over it.”

URL：https://developer.android.com/security/fraud-prevention/activities#HIDE_OVERLAY_WINDOWS ；精确 API：https://developer.android.com/reference/android/view/Window#setHideOverlayWindows(boolean) （API 31；该方法要求 `HIDE_OVERLAY_WINDOWS`，不能把仅声明 permission 直接视为已调用隐藏）。

**H** `View` 背景透明即满足 `LayoutParams.alpha` 条件，或一层 0.8 则多层永远合规，均不可默认。**T** 测窗口真实 bounds/alpha/flags、多 overlay 重叠、IME、权限设置页、宿主屏蔽浮层、特殊权限拒绝/撤销。宿主拒绝时应明确降级而非要求绕过。

### C03 Android：MediaProjection 不是一次授权永久截图

**F / A04** API 21 引入；Android 14/API 34 增加单 App 共享：
> “Your app must request user consent before each media projection session.”
> “A session is a single call to createVirtualDisplay().”
> “A MediaProjection token must be used only once to make the call.”

URL：https://developer.android.com/media/grow/media-projection#user-consent

Android 14+ 文档列出重复使用 consent Intent 或同一 projection 再次创建 virtual display 会抛 `SecurityException`。单 App 共享不包含状态栏、导航栏、通知等系统 UI。

**H** 授权对象、投影范围、捕获内容就是用户当前所看页面，均需证明；单 App 模式和整屏模式不能混为一谈。**T** 首次同意、取消、系统停止、换共享对象、进程重启、锁屏恢复后重启会话；用户未重新同意前不得复用失效会话或展示旧帧为新帧。

### C04 Android：FGS / 会话终止 / 尺寸变更是主链路，不是边角异常

**F / A04** target Android 14+ 需 `FOREGROUND_SERVICE`、`FOREGROUND_SERVICE_MEDIA_PROJECTION`，服务声明 `foregroundServiceType="mediaProjection"`，调用 `startForeground()`。
> “A stopped media projection session can no longer create a new virtual display”
> “use the onCapturedContentResize() callback to resize the capture.”

URL：https://developer.android.com/media/grow/media-projection#foreground-service-permission ；同页 Resource recovery、Size changes。

Android 15 QPR1+ 文档说明投影状态栏 chip、锁屏自动终止。Android 14 相关 resize 回调要按运行系统/API gate 处理。

**F / A05** FGS 类型规则及 mediaProjection 运行前提来源：https://developer.android.com/develop/background-work/services/fgs/service-types#media-projection （不可仅凭 manifest 存在认为运行顺序正确）。
> “the user must grant the permission before you can create the service.”

同页明确：先 `createScreenCaptureIntent()` 获用户同意，再创建前台服务，之后才调用 `getMediaProjection()`；target Android 15+ 不得由 `BOOT_COMPLETED` 启动此类型 FGS。

**T** chip 停止、锁屏、另一捕获启动、服务/进程被杀、旋转、分屏、折叠内外屏、共享窗口 resize；检查 `onStop()`、VirtualDisplay/Surface/ImageReader 释放、UI 停止态、重授权、letterbox 与坐标变换。FGS 保活不能推导无限后台运行。

### C05 Android：FLAG_SECURE / 敏感页面是明确边界，不应以 OCR 绕过

**F / A01** `FLAG_SECURE`（API 1）：
> “preventing it from appearing in screenshots or from being viewed on non-secure displays.”

URL：https://developer.android.com/reference/android/view/WindowManager.LayoutParams#FLAG_SECURE

**F / A03** 官方安全文档：
> “When the screenshot is taken the resulting image is blank.”

URL：https://developer.android.com/security/fraud-prevention/activities#FLAG_SECURE

**解释边界**：blank/黑块/局部缺失的实际表现随路径/系统/宿主而变；不能承诺所有敏感 App 都以同一种错误返回。新版 `View.setContentSensitivity` 亦可令投影中的窗口敏感，不能只检查单一标志。

**T** 自有安全测试宿主设置 secure，对比普通宿主；验证不上传空白图、不幻觉补字、不用旧图替代、无静默扩大权限。测试隐私内容用合成数据，不采集真实支付/密码。

### C06 Android：acquireLatestImage 不保证“隐藏浮层之后的新画面”

**F / A06** ImageReader（API 19）：
> “Acquire the latest Image from the ImageReader's queue, dropping older images.”
> “Returns null if no new image is available.”

URL：https://developer.android.com/reference/android/media/ImageReader#acquireLatestImage()

同页说明 `maxImages-currentAcquiredImages < 2` 时不按预期丢旧图；未 close 会耗尽队列。**latest 是队列最新，不是用户此刻视觉的无条件同步屏障**。

**F / A07** Image timestamp（API 19）：
> “The timestamps for the images from different sources may have different timebases therefore may not be comparable.”

URL：https://developer.android.com/reference/android/media/Image#getTimestamp()

**H** 隐藏浮层后固定延时 N ms 就无残影；`image.timestamp` 可直接减任意系统时钟；OCR 结果晚回来仍对应当前页面——这三项都不能以文档证明。

**T** 给合成宿主每页/每帧加入递增 ID、时间标志，给自身浮层加测试水印；记录请求ID、隐藏/提交事件、取帧时间/帧戳、裁剪变换版本、OCR 起止、呈现时页面ID。用实际帧 ID 证明新鲜度；不能只看回调到达时间。验证重复内容时仍能识别旧请求；翻页/旋转/取消后晚回结果不得覆盖新状态。分别测整屏与单 App 投影，确定自身浮层是否进入取帧（不预设两者相同）。固定等待/清队列可作为待比较策略，不是本包批准的实现。

### C07 Android：Accessibility 节点与手势分发不是万能无权限兜底

**F / A08** 官方 API：
> “Starting an accessibility service is triggered exclusively by the user explicitly turning the service on in device settings.”

`dispatchGesture`（API 24）要求声明 `canPerformGestures`：
> “Any gestures currently in progress, whether from the user, this service, or another service, will be cancelled.”

URL：https://developer.android.com/reference/android/accessibilityservice/AccessibilityService ；https://developer.android.com/reference/android/accessibilityservice/AccessibilityService#dispatchGesture(android.accessibilityservice.GestureDescription,android.accessibilityservice.AccessibilityService.GestureResultCallback,android.os.Handler)

取窗口内容需相应 capability（`canRetrieveWindowContent`），并不保证宿主提供全部语义。手势分发 boolean 表示是否 dispatched，不等于目标点击/翻页业务成功；应看完成/取消回调和宿主变化证据。

**F / A09** Play 政策把工具资格与其他合规使用分开：
> “We are not blocking use of this API, but we will require prominent disclosure of the API’s use for any app that is not an accessibility tool.”

URL：https://support.google.com/googleplay/android-developer/answer/10964491?hl=en

该政策还要求声明/审核；只有以帮助残障用户为主要目的才可声明 `isAccessibilityTool`；禁止自主发起、计划和执行动作/决策的自动化，同时区分静态人定义规则。API 总述“should only be used…”与商店对非 tool 的申报途径应同时交给评审，不选择性引用成“一律禁止”或“随便可用”。

**T** 无服务/拒绝/撤销、空节点/过期节点、WebView/Canvas、多语言、密码节点、手势被用户打断、放大/触摸探索。**H** 为翻译需求引入此权限是否必要且可过审，等待产品用途/分发渠道明确，不在此定论。

### C08 iOS：可证的是沙箱与 App 内事件路由；不能偷换成“系统所有跨 App 功能绝对不可能”

**F / I01** Apple 平台安全（页面发布日期 2024-12-19）：
> “All third-party apps are sandboxed.”
> “If a third-party app needs to access information other than its own, it does so only by using services explicitly provided by iOS, iPadOS, and visionOS.”

URL：https://support.apple.com/guide/security/security-of-runtime-process-sec15bfe098e/web

**F / I02** 当前 UIKit responder 文档：
> “Learn how to handle events that propagate through your app.”
> “The only property that doesn’t change is the view.”

文档指定 touch 的 first responder 为发生触摸的 view；hit-test 在 view hierarchy 中寻找；触点移出原 view 也不改变关联 view。
URL：https://developer.apple.com/documentation/uikit/using-responders-and-the-responder-chain-to-handle-events

**F / I03** App Store 2.5.1：
> “Apps may only use public APIs and must run on the currently shipping OS.”

URL：https://developer.apple.com/app-store/review/guidelines/#software-requirements

**精确评审口径**：这些证据支持普通 UIKit window/gesture recognizer 是本 App 的事件机制，不构成任意跨 App 透明选字层/触摸监听/注入的授权依据。本包未找到可支持该承诺的通用公开 API；**这不是根据“没搜到”断言所有系统扩展、辅助技术、受管设备或未来 SDK 都绝对不可能**。主张跨 App 常驻任意交互者须提供具体公开 API、entitlement、目标 OS、官方文档及分发可行性。系统 PiP/特殊扩展的存在也不能反推通用覆盖触摸权限。

**T** 只在有合法 API 候选时实测实际能力；不要用越狱/私有 API 原型证明 App Store MVP。

### C09 iOS：分享/截图导入/文档导入是明确系统路径，但有上下文与交互成本

**F / I04** Share extension（归档指南，不能替代当前 SDK 约束）：
> “users tap the Share button and choose a Share extension”
> “contains the user’s initial text and any attachments”

URL：https://developer.apple.com/library/archive/documentation/General/Conceptual/ExtensibilityPG/Share.html

**F / I05** 扩展生命周期：
> “An app extension is not an app.”
> “An extension typically terminates soon after it completes the request”

URL：https://developer.apple.com/library/archive/documentation/General/Conceptual/ExtensibilityPG/ExtensionOverview.html

这只能获取 host 实际提供的 item/附件/URL；不能假定全文/登录后的网页/不可选字页面会共享同样内容。Share vs Action extension 是否语义适配待核（Share 指南本身提醒不合适的任务应选择其他 extension point）；不能依靠归档文档把所有现代 extension 的限制一概外推。

**F / I06** Photos picker（PHPicker 基础 iOS 14+；本文样例含 iOS 15 选项）：
> “Apps don’t need to request photo library permission when using either class”
> “An app can’t take screenshots of content and can only read the assets that the user selects.”

URL：https://developer.apple.com/documentation/photokit/selecting-photos-and-videos-in-ios

第二句的 **content 指此 out-of-process picker 中的内容**，不得断章取义为所有 iOS 截图能力的绝对结论。合理候选是用户先用系统截图，再分享/选择这张图片；图片已存在不等于 App 可悄悄捕获其他 App。

**F / I07** 文档选择器（类 iOS 8+，具体 initializer 需再核 SDK）：
> “A view controller that provides access to documents or destinations outside your app’s sandbox.”

URL：https://developer.apple.com/documentation/uikit/uidocumentpickerviewcontroller

外部 URL 需成对 start/stop security-scoped access；外部文件读写协调、书签、provider 下载/文件被移走是额外成本，不能直接持久存裸 URL。

**T / 成本** 截图动作→打开分享/切 App→选择扩展/图片→载入→OCR→结果→返回阅读的点击数、耗时、取消率；源 App 不提供分享、只提供 URL/缩略图、iCloud 未下载、类型不支持、超大图/多页 PDF/扫描 PDF/加密 PDF、扩展内存终止、超时、文件权限失效；长截图不保证包含任意 App 的完整正文。导入后处理仅是候选路径，未确定 MVP 取舍。

### C10 iOS：ReplayKit 有系统交互/缓冲路径，不提供任意跨 App 触摸权；当前文档版本出现迁移信号

**F / I08** `RPSystemBroadcastPickerView`：
> “when tapped, shows a broadcast picker.”
> “Use ScreenCaptureKit SCContentSharingPicker instead”

URL：https://developer.apple.com/documentation/replaykit/rpsystembroadcastpickerview

本次页面显示 iOS/iPadOS 12.0–27.0 Deprecated；不是“目前所有旧 OS 不能用”。

**F / I09** `RPBroadcastSampleHandler`：
> “An object that processes buffer objects as received from ReplayKit.”
> “No longer supported”

URL：https://developer.apple.com/documentation/replaykit/rpbroadcastsamplehandler

本次页面/DocC 元数据为 iOS 10.0 introduced / 27.0 deprecated。Overview 仍描述视频/音频 sample buffers 和开始/暂停/恢复/结束回调；serial 回调意味着重 OCR 阻塞处理是需评估成本，不代表系统帧率或内存预算已有保证。

**F / I10** `SCContentSharingPicker`：
> “An instance of a picker presented by the operating system for managing frame-capture streams.”

URL：https://developer.apple.com/documentation/screencapturekit/sccontentsharingpicker

本次页面显示 iOS/iPadOS 27.0+；同页仍有 “someone’s Mac” 字样，可能存在通用叙述未更新。**阻塞：尚未核验项目 Xcode/SDK、27 的发行状态及真实设备能力；不得把新平台标记当已可覆盖项目支持版本，也不得沿用“ScreenCaptureKit 永远仅 macOS”的旧断言。** 未由 picker 事实证明捕获范围/受保护内容/跨 App UI 控制权。

**F / I03** 2.5.14：
> “Apps must request explicit user consent and provide a clear visual and/or audible indication”

该条包含 screen recordings 和其他 user inputs。需用户可见开始/停止、权限/敏感数据处理、帧裁剪与新鲜度、扩展资源限制、OCR 处理频率、回到阅读上下文的成本；本包不证明系统允许无感常驻翻译浮层。

## 2. OCR 补充证据：精度/成本不是“截图以后自然解决”

**F / O01** Google 官方 ML Kit 文档：
> “Smaller images can be processed faster.”
> “Might have to wait for model to download before first use.”

URL：https://developers.google.com/ml-kit/vision/text-recognition/v2/android

bundled 与 Play Services 动态模型有体积/首次可用性差异；Latin 与其他脚本实时性不可混称。**版本冲突需保留**：本次 Page Summary 写 API 21+，正文 Before you begin 明确 “This API requires Android API level 23 or above.”；不选摘要作为兼容保证，以锁定依赖版本的构建/发行说明核验。官方建议丢帧的 Camera/CameraX 例子不能直接当 MediaProjection 已实现相同背压。

**F / O02** Apple Vision：
> “all of Vision’s processing happens on the user’s device”
> “The rectangles it provides are in normalized coordinates.”

URL：https://developer.apple.com/documentation/vision/recognizing-text-in-images

本文还说明 fast/accurate 路径、语言及 API revision 会影响支持范围；accurate 中文框可能是行/行片段，而不是可直接点击的单词边界。此处设备端隐私只覆盖 Vision 处理，不覆盖应用后续翻译请求/日志/缓存。Vision OCR 常用 `VNRecognizeTextRequest` 为 iOS 13+，确切语言/版本应查询 API 而不是对所有设备硬编码。

## 3. 需要统一最新远端代码事实包提供的原文（不猜现有路径/实现）

协调方交付每项：远端 URL、仓库/分支、完整 commit SHA、采集时间（Macau）、PR head/base SHA 与状态、工作树是否有本地差异。一个评审不要混用多个未标识版本。

| 路径类别（不是声称当前仓库有这些文件） | 必须进入 prompt 的原文及上下文 |
|---|---|
| Android build/manifest | min/target/compile SDK、依赖精确版本、权限、service type/exported、accessibility metadata、相关 API gate |
| Android overlay/service | WindowManager add/update/remove、真实 type/flags/alpha/bounds、权限检查/撤销、触摸 listener / DOWN 到 CANCEL 状态机、输入/输出模式切换 |
| Android capture | consent ActivityResult、FGS start 顺序、getMediaProjection/createVirtualDisplay、callback 注册/onStop、所有资源释放与异常分支 |
| Android frame/OCR | ImageReader/maxImages/acquire/close、pixel/row stride、旋转/crop/letterbox 变换、隐藏浮层/新鲜度判定、任务代次/取消/过期结果拒收、OCR 模型及语言配置 |
| Android Accessibility（若有） | 服务声明、capabilities、节点读取/过滤、手势分发及回调、用户启停、披露说明和调用目的；不存在也需明确 |
| iOS targets/entitlements | deployment target/SDK、extension point/activation rules、App Groups、Info.plist 权限说明、实际能力声明 |
| iOS import/extension | NSExtensionContext/NSItemProvider 类型处理、complete/cancel、共享容器、Photos/Files picker、security-scoped URL 获取/释放、文件类型/页数限制 |
| iOS capture/OCR（若有） | ReplayKit/ScreenCaptureKit runtime gate、picker/用户停止、buffer 生命周期/节流、Vision revision/languages、方向/坐标、旧任务作废 |
| 双端共用业务 | 输入→OCR→翻译→显示/收藏/重试的状态流、超时/取消/去重、原文与译文定位、网络/离线条件、是否与阅读/学习持久化混合 |
| 安全/资源/质量 | 上传 payload 裁剪/脱敏、日志/崩溃报告/缓存/备份/删除、额度/用量统计、权限撤销恢复、测试用例与测试结果/设备/OS |

每段原文附 `repo@fullSHA:path:Lx-Ly`、文件 SHA-256，必要时连同调用者/被调用者/配置定义；只给函数签名或“已支持 OCR”的总结不可接受。生成代码/构建产物标明来源。大文件可挑相关完整函数，但不可剪掉错误/取消/清理分支。未找到的能力写“本次检索未见”，而不是证明整个仓库绝不存在。

## 4. 双端 MVP 验收建议（讨论候选门槛，不决定功能清单）

### 4.1 统一任务与计分

- 任务基准：用户在真实阅读上下文遇到不懂的文本，主动取入指定片段，得到与该片段相符、能确认来源的可用结果，再返回继续阅读。若学习/收藏属于核心，单列任务，不用“已翻译”替代“已学会”。
- Android 至少比较：系统可选字/分享可用路径、不可选字节点路径（若存在）、截图 OCR 路径（若存在）；iOS 至少比较系统选字/分享、截图选择/分享、文件导入。不存在的路径标“未实现/候选”，不能测成已支持。
- 成功要有结果正确性 + 当前来源匹配 + 可恢复阅读；失败必须可解释且不悄悄继续捕获/上传。取消不算错误，但要单独计入实际完成率的分母。报告所有尝试，不剔除拒绝授权的人。

### 4.2 验收矩阵

| 场景 | 两端建议验收事实 | Android 特有检查 | iOS 特有检查 |
|---|---|---|---|
| 流程成功 | 正确目标/顺序/语言；原图/片段对应；结果有来源；返回不丢阅读位置 | 不阻断原 App 日常点/滚；浮层坐标对齐 | 分享内容确为 host 提供，截图导入无误选/方向错 |
| 失败/离线/模型缺失 | 明确可重试/替代路径，不无限 spinner，不重复扣量/发送 | 模型未下载、空帧/空节点、FGS 启动错误可诊断 | iCloud 下载、provider 错误、扩展终止、解码/加密 PDF 错误 |
| 取消/超时/晚返回 | 各阶段取消后无结果覆盖/幽灵浮层；重试不会接上旧任务 | DOWN/CANCEL、gesture callback 与任务代次关联 | picker/extension cancel、dismiss 后 load completion 无错误弹回 |
| 敏感内容 | 不绕过保护；不把空白当成功；缓存/日志不泄露；上传前范围清楚 | FLAG_SECURE、宿主隐藏 overlay、整屏含通知风险 | picker 隔离、屏幕录制明确同意/指示；不能暗采其他内容 |
| 翻页/滚动/旋转/折叠 | 每次结果绑定页面ID与变换版本，旧结果被丢弃/标旧；无错位操作 | viewport/letterbox/density/insets、内外屏/分屏 | EXIF、图片方向、多页顺序、App/scene 尺寸变化；折叠仅在实际目标设备存在时纳入 |
| 拒绝授权 | 不循环弹窗/强制跳设置；说明此路径不可用及可用替代 | SAW、projection、Accessibility 分别拒绝，不能相互冒充 | 照片 picker 无需广泛图库权限；不能为导入索要全库权限 |
| 撤销/停止/重启 | 立即进入不可用/停止状态，释放资源；恢复需所需同意；没有“旧成功” | 系统 chip/锁屏/onStop、SAW 或服务关闭、进程重启 | 系统结束广播、provider 权限失效、扩展/主 App 单独终止 |

建议测试分层：项目最低支持版 + 当前实际稳定版 + 关键行为变更版；Android 覆盖 API 31/34/15 QPR1 相关行为，真机至少一个接近原生和一个主要 OEM，另有折叠设备若项目承诺；iOS 以实际部署范围与已发行 SDK 为准，不因网页出现 27 就把它标成正式支持。标明机型、OS build、targetSDK、构建 SHA、系统语言、字体缩放、网络、源 App/版本。先用合成敏感内容与受控宿主做机制验证，再测授权的真实阅读材料。

## 5. 截图 OCR 付出收益：可测方案而非“值得/不值得”的结论

### 5.1 对照实验

- 同一组目标段落/任务做配对测试，随机化路径次序；比较用户当前可用最简单路径（系统选字/分享/手动截图导入），不是人为选一个失败基线。不可选字目标单列增量覆盖率。
- 分层样本：原生文字、WebView/Canvas、图片/漫画、扫描 PDF、多栏/表格、小字/混排/低对比；中英及目标语言、长截图、低端机、离线首次模型下载。分别列页面数、参与人数、尝试数；小样本仅作探索。
- 首次用户与熟练用户分开；权限说明/授权/模型下载计入首次成本；已授权温启动单列。Android 整屏/单 App、iOS 截图/分享/文件各自报表，不平均掩盖差异。

### 5.2 指标与定义

| 指标 | 建议定义/记录 |
|---|---|
| 有效覆盖 | 所有目标中能合法取入且人工确认可用的比例；另报非 OCR 无法处理而 OCR 成功的增量数 |
| 端到端成功率 | 得到匹配当前片段的可用译文并返回阅读的任务数 / 全部开始尝试；授权拒绝、取消、超时另列但不从总漏斗消失 |
| 时间/操作成本 | 触发→可用结果、触发→返回阅读 P50/P95；tap、手势、切 App、授权系统 sheet、裁剪/重选次数；首次/温启动分别报 |
| OCR 质量 | CER/WER（给清洗规则）、阅读顺序错误、漏行/多抓、目标命中、数字/专名错误；下游译文人工盲评，不以 OCR confidence 代替准确率 |
| 新鲜度/自采污染 | 旧帧或旧任务结果呈现 / 所有呈现；含自己水印/译文/OCR UI 的帧 / 所有取帧；页面帧ID/变换ID可回溯 |
| 交互破坏 | 原宿主误点、滚动被吃、重复点击、手势取消、位置丢失、需要杀 App 恢复的次数/任务 |
| 资源 | 取帧/OCR CPU 时间、峰值内存、耗电/温升、帧处理积压、泄漏、安装体积/下载大小、会话结束后残留资源；同机基线对照 |
| 隐私与网络 | 捕获面积/目标面积、目标外文字量、实际上传图片字节/文本字符、缓存寿命、日志敏感内容；用拦截/测试桩验证，不真实外发私密内容 |
| 经济成本 | 每成功任务的实际翻译/OCR请求数、token/计费单位、传输；只有供应方真实 usage/账单有数据才填金额，不用估计当实付 |
| 可发现性/信任 | 首次独立完成率、授权转化/拒绝原因、对录屏是否正在进行的理解、取消/停止可发现性 |

新鲜度定量：`t_frame`、`t_acquire`、`t_ocr_end`、`t_present` 要分别记录；不同 timebase 未校准前不可直接做差。把受控宿主帧ID/页面ID作为内容真值。实际屏幕不再变化时要区分“同内容有效帧”和“已过时页面”，不能仅靠像素相同率。

### 5.3 可讨论的发布闸门（**提议，不是行业事实/本轮批准**）

- 安全契约候选：合成敏感集**观测到 0 次**越权上传/保护绕过/取消后继续捕获；规定样本量与测试面，不把 0 次观测说成概率为零。
- 正确性契约候选：指定翻页/旋转/取消压力集**观测到 0 次**跨页面旧结果被当当前结果；出现即阻断发布排查。非敏感空识别允许明确失败，不允许伪成功。
- 体验阈值留待统一研究后共同定：`成功率 ≥ S%`、`P95 ≤ T秒`、`首次授权到成功 ≤ A步`、`相对基线净节省 ≥ Δ秒`、`新增可用页面 ≥ C个百分点`。先跑 pilot 再填 S/T/A/Δ/C，避免先验拍数。
- 综合收益呈现增量覆盖、完成率、净时间差、权限/隐私负担、资源/维护成本的并列表，不用一个未经用户权重校准的总分决定优先级。

## 6. 未来 DeepSeek 调用上下文的实际打包清单（本轮绝不调用）

### 输入封套

1. 用户当前任务/成功标准原话、四方角色、明确本次仅独立评审不改代码/不自行定案；列待回答反证问题。
2. 统一最新远端源码身份：repo、branch、commit SHA、PR head/base SHA、采集时间、是否已合并、本地差异说明。禁止把 PR 描述当实现。
3. **真正内联源码原文**：按第3节类别组装完整相关函数+配置+异常/取消/清理路径；每段带 `repo@SHA:path:Lx-Ly` 和文件/片段 SHA-256。若有调用链依赖应一同内联，不能只说“代理已经看过”。URL/本地路径对模型不可自动等价于已读内容。
4. 本证据包的有关原文引句、完整官方 URL、版本门槛/不确定性；附官方快照 SHA256。尤其保留 NOT_TOUCH_MODAL 的 outside、latest 的 queue、Photos picker 的 content 上下文，以及 iOS 27 文档标记的发行状态未核。
5. 协调方竞品材料：官方功能页短引文+URL+采集时间+平台/版本/地区/付费条件；营销宣称与设备验证分开。需要“在哪种内容取入、多少次系统交互、是否录屏/无障碍、如何返回原文”的事实；不得仅转传竞品名或代理总结。
6. 构建/设备证据：build SHA、机型/OS/API/SDK、步骤、原始可脱敏日志/测试断言、成功/失败/取消样本；没有实测明确标缺口。
7. 明示未知与冲突，要求 DS 对每项结论引用源码定位/证据ID；缺证时列待证实验，不补写当前实现。输出平台能力/代码事实/产品假设/实测结果分栏，再给条件化优先级建议，避免无依据选定最终核心。

### 一次请求前的停止条件与审计

- **前置阻塞**：统一源码原文与竞品来源未到齐；本轮不可发请求。父代理交付后也先检查是否漏版本/关键取消分支/是否含密钥或个人敏感数据；有则脱敏并保留结构，不传凭据。
- 不在本轮验证余额、密钥或模型；此前路由声明不当作本轮成功证据。未来由获授权执行者复核官方当前模型/参数及余额，并遵守一次、小规模、不充值的边界。
- 未来高推理分析应预留足够输入与输出 token；若源码/材料超限，先按功能挑完整调用链，不静默截断；输出截断不视为完成。不得仍用只适合回复 OK 的短上限评审复杂设计。具体上限由当前官方模型限制及预算决定，本包不伪定参数为已生效。
- 保存最终 prompt 文件及 SHA256（含真正传入的全部源码/引文），模型请求 body 的脱敏副本、请求 model/实际返回 model、thinking 与 reasoning_effort、HTTP 状态/request id、finish_reason、usage（输入/输出/推理/缓存字段以实际返回为准）、返回原文、实际费用若可得。模型别名返回 ID 不证明底层权重版本。
- 无真实成功/usage 则只能标“配置/尝试”，不能称完成；余额不足/授权失效立即停，不充值、不重试成批调用。

## 7. 交接状态 / 阻塞

- 已备：10项平台反证、官方短引句/URL/适用范围、源码原文需求、双端验收矩阵、OCR付出收益指标、未来真实上下文封套。
- 未备且不冒充：最新统一远端代码、竞品统一包、项目真实 SDK/target/权限/分发方式、设备证据、任何真实 DS 本轮输出。
- 重要待核：iOS 27 新旧捕获 API 文档与实际可部署版本；Android ML Kit 文档摘要/正文 API 门槛不一致；overlay穿透/新鲜度/坐标/敏感页面都需真实构建与设备验证。
- **保持待统一包状态；不做双端最终功能设计结论。**

## 附录：本地官方证据索引

快照用于核对引句；Apple JSON 的 `metadata.platforms` 保留 availability/deprecation。SHA256 是提取后证据的校验值，不冒充供应方签名。I01 为首次成功 WebFetch 的短引句摘录；后续完整快照请求收到 HTTP 429，未重试，manifest 保留这一限制。

| 证据ID | 本地文件（相对本文件） | SHA256前12位 |
|---|---|---|
| A01 | `sources/android-window.txt` | `896d68be4783` |
| A02 | `sources/android-motion.txt` | `d1d173632492` |
| A03 | `sources/android-sensitive.txt` | `a1df74fe63b0` |
| A04 | `sources/android-projection.txt` | `2cfc3ae0d8e8` |
| A05 | `sources/android-fgs.txt` | `6da9ab04dfde` |
| A06 | `sources/android-image-reader.txt` | `bed5e9314ef7` |
| A07 | `sources/android-image.txt` | `ff2e3269b2c0` |
| A08 | `sources/android-accessibility.txt` | `283b2d748dee` |
| A09 | `sources/android-play-accessibility.txt` | `9e1fb14bfc6b` |
| I01 | `sources/apple-sandbox.txt` | `d662990e059b` |
| I02 | `sources/apple-responder.txt` | `c83dc7b8f910` |
| I03 | `sources/apple-review.txt` | `9670f76a0cde` |
| I04 | `sources/apple-share.txt` | `86cbdd555b48` |
| I05 | `sources/apple-extension.txt` | `3e87c468e417` |
| I06 | `sources/apple-picker.txt` | `1448a872fa63` |
| I07 | `sources/apple-document.txt` | `d470e864c514` |
| I08 | `sources/apple-broadcast-picker.txt` | `377eb6c21010` |
| I09 | `sources/apple-broadcast.txt` | `343b3fa405cd` |
| I10 | `sources/apple-capture-picker.txt` | `fa7f289e6c5e` |
| O01 | `sources/android-mlkit.txt` | `26e5628637fa` |
| O02 | `sources/apple-vision.txt` | `7b0ddaef8487` |

## 后续交接更新（2026-11-23 13:40 后，Macau UTC+8）

协调方已提供统一审计与竞品材料，已逐页读取至末尾。没有读取仓库/密钥/环境凭据，也未向模型发送。审计基线为 `54ffd35e205e3e8fd7ad18e1310af13333487f1d`，未合并/无新真机证据是协调方事实包的报告，非本执行者重新远端核验。

**必须纠正的可疑推断**：代码审计第4.2节把 `SCContentSharingPicker` / `SCStream` 写成 iOS 16+ 路径。官方当前 picker 页面给 iOS **27.0+**，不是16。编译条件中有 `#available(iOS 16, *)` 或存在符号调用，不证明该API在iOS16可运行；还需完整 `#if canImport` / target / SDK / availability / 错误路径原文及构建实机证据。同样，“ScreenCaptureKit仅macOS”也是与本次官方页面不符的过度断言。不能把审计中的“代码支持”直接传成项目部署范围内真机可用。

竞品包中的 iOS27 Accessibility Reader 应保留版本/设备/地区/发行状态约束，不能认为所有现存 iPhone/iPad 已可用；Android Circle滚动翻译也不能外推Fold5/澳门当前设备一定可用。两者为必须对照的条件性强基线，不是本执行者实测。

本轮仍无DS真实输出。下游如执行模型评审，应明确审计片段带省略号/伪码（例如 `startCapture { ... }`、Share扩展仅注释），不是完整可编译源码；本包只可给事实包文件哈希，不能伪造这些仓库原文件的哈希。
