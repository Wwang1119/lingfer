# Grok 第一轮独立判词（草案，非四方共识）

2026-11-23，Asia/Macau。已完整阅读379行代码审计事实包（来源资产01M83EHJKV0M8BQD9DDM1FJFAK.md），结合本轮competition.md。未自行扩展仓库调查，未联系其他模型，未运行外部模型请求，未编译/真机验证。以下代码结论只针对远端PR #1 head `54ffd35e205e3e8fd7ad18e1310af13333487f1d`，不代表用户电脑未推送内容。

## 0. 先纠正一项足以影响苹果路线的事实

**ScreenCaptureKit并非只能macOS；2026-11-23的Apple官方API明确已支持iOS/iPadOS27。事实包的“iOS16+”则不成立。** 两种极端说法都要禁止：不能说iOS永远不支持，也不能说现有iOS16分支已可用。

本轮WebFetch成功核验：
1. https://developer.apple.com/documentation/screencapturekit
   - 可用平台：iOS27.0+ / iPadOS27.0+ / Mac Catalyst18.2+ / macOS12.3+ / tvOS27.0+ / visionOS27.0+。
   - “ScreenCaptureKit replaces ReplayKit for screen streaming and mirroring. A broadcast extension is no longer necessary.”
   - 需屏幕录制许可，声明NSScreenCaptureUsageDescription；后台捕获需相应后台执行模式。
2. https://developer.apple.com/documentation/screencapturekit/sccontentsharingpicker
   - iOS27.0+ / iPadOS27.0+ / Mac Catalyst18.2+ / macOS14.0+（其余按页面）。
3. https://developer.apple.com/documentation/screencapturekit/scstream
   - iOS27.0+ / iPadOS27.0+ / Mac Catalyst18.2+ / macOS12.3+。
4. https://developer.apple.com/documentation/screencapturekit/scstreamconfiguration
   - 同样iOS/iPadOS27.0+。
5. https://developer.apple.com/documentation/screencapturekit/capturing-screen-content-on-ios
   - 官方样例要求iOS/iPadOS27.0+与Xcode27.0+，真设备需27+。
   - full-display调用picker.present()；in-app调用presentForCurrentApplication()，后者只限本App拥有的windows/layers。
   - 声明screen-capture维持full-display后台流；样例audio用于麦克风采样，**不能把audio后台模式自动当译文PiP的合理性证明**。
6. https://developer.apple.com/documentation/screencapturekit/sccontentsharingpicker/present()
   - 该方法也是iOS/iPadOS27+。
7. https://developer.apple.com/documentation/bundleresources/information-property-list/uibackgroundmodes
   - 值列表包含screen-capture；key本身早年可用，不代表这个值或ScreenCaptureKit从iOS4/16就支持。

### 对代码包的精确裁决
- 包中133行“iOS16+编译分支”应改为：**存在ScreenCaptureKit源码调用；iOS27+公开API路径有官方依据，项目是否编译/可达/捕获跨App仍未证明。**
- 20、133、166、215、292、318、332行涉及iOS读屏资产/权限的说法要保留版本前提。
- “无ReplayKit广播target”本身**不再足以证明iOS27捕获路径缺失**，官方明确新API不需要广播扩展。
- 事实包155–161行的SCStream创建与输出摘录，形态与官方样例相符，故不能仅凭API名字判为误放macOS代码；但没有文件头、availability、target membership、SDK/部署配置、调用方，无法断定是合法27分支、被条件排除、旧代码未编译，还是会触发编译错误。
- 如果真的只有@available(iOS16,*)或if #available(iOS16,*)包住直接调用27+类型，且该代码在iOS target有效编译，通常仍需更高availability保护/隔离；canImport只说明SDK模块能导入，不等于部署版本满足API。这里是待验证条件判断，不谎称已见完整上下文。
- 新API解决的是**合法取得用户选择的屏幕流**，不是任意App触摸覆盖/坐标点击，也不证明PiP文本卡能审核通过或值得用。

### 请父代理让原cloud agent定向补读（我不扩仓）
同SHA，只需以下片段，不要再全仓扫一遍：
A. `ios/Runner/LiveScreenCapture.swift`：文件开头imports/#if及顶层class/extension的@available；约1353–1366整个startCapture方法前后；picker创建/配置/present与observer回调的完整方法；返回Flutter“不支持”的分支。若方法分散，只摘相关方法及各自条件编译包围层。
B. 注册/调用该类的iOS AppDelegate/插件：实例化、if #available、canImport/targetEnvironment条件。并确认是否确实从iOS Flutter入口可达，而非仅脚本存在。
C. `ios/Runner.xcodeproj/project.pbxproj`：LiveScreenCapture.swift是否属于Runner编译源（若同步文件夹则摘所属规则）；Runner实际SDKROOT、SUPPORTED_PLATFORMS、IPHONEOS_DEPLOYMENT_TARGET、条件Swift flags；不是要求完整pbxproj。
D. 实际使用的Xcode/SDK版本与最近**该SHA**的iPhoneOS编译输出/错误；没有就明确没有，不用文档TestFlight叙述顶替。仅请求审计者提供现有证据，本轮未自行触发构建。
E. Runner有效Info.plist中的NSScreenCaptureUsageDescription、screen-capture/audio及相关capability/entitlement；不同target不要混。
F. Flutter `supportsLiveCapture`判定与UI入口约30–60行；iOS27以下是否错误显示可用。补PiP启用、内容帧/音频处理的必要条件即可，暂不深挖所有PiP代码。

## 1. Apple系统竞品条件复核（不能泛化“所有苹果都有AI翻译”）

本轮再次WebFetch：
- https://support.apple.com/guide/iphone/read-listen-text-apps-accessibility-reader-iph406a46ab8/ios
- https://support.apple.com/guide/ipad/read-listen-text-apps-accessibility-reader-ipadb84a63c6/ipados
- https://support.apple.com/en-us/121115 （2026-11-05发布）
- 对照旧版 https://support.apple.com/guide/iphone/read-listen-text-apps-accessibility-reader-iph406a46ab8/26.0/ios/26.0

**基础Reader**：官方说any app，全屏读/听、调字色/字体/行距；先在辅助功能开启，再通过已配置的三击快捷键/控制中心唤起。iOS26版文档已出现基础能力，且明示无文字时会提示；26版未列AI翻译。因此不能把基础Reader和27版AI功能混为同一硬件门槛。

**27版AI增强**：当前iPhone/iPad操作手册明确可cleanup/summary/translate，翻译目标需在Preferred Languages。iPhone手册列15Pro/15ProMax或16及以后机型；更完整的Apple Intelligence需求页另明确iPhone Air/Duo。iPad为mini A17Pro及以后、M1及以后。设备语言与Siri语言需同为支持语言，并需足够下载空间；部分功能/地区/语言有限制。不要拿Siri AI Beta那组6语言/EU限制套给普通Reader翻译。

**中国大陆限制**：需求页明说大陆购买设备当前不能用AI；非大陆购买设备在身处大陆且Apple Account地区同为大陆时也不能。澳门所在地本身不足以判定，仍须实际型号、购买地区、系统、账号地区/语言。翻译精度、受保护内容、扫描公式/双栏的兼容，官网any app不保证，本轮无实测。

需求总览的功能表只明确列Reader清理/摘要，具体Reader操作页列翻译：可据具体帮助确认官方提供翻译选项，但不应外推所有AI Reader任务准确率/语言。第一轮competition.md关于Reader方向成立，需加上以上版本/设备细分。

## 2. 独立产品判词：不是“全App翻译器”，也不先做大而全学术工作站

**主场景候选：中文大学生在自己的设备上持续读一份外语论文/教材，卡在一段时得到可核对的最小帮助，然后回到原文继续。** 小说不可选字是必须如实处理的旁路，不把它冒充论文文件入口已经覆盖，也不因这一个场景把全产品锁死为全局悬浮。

**产品承诺草案**：“读原文时，不因一段看不懂就离开阅读；帮你理解这一处，并准确回到这里。”

“可选文字查词+固定阶梯复习”已有闭环，但很难单独胜系统/Reader；“截图OCR翻译一页”技术零件更接近，却同样没有竞争独立性。两者都不能仅因代码已多而升级为战略。应验证的产品对象是**阅读连续性+可核对的出处**，而不是某个捕获API。

**首个验证楔子**：10–30页的英语课程论文/教材节选，正常文本和扫描页都纳入；不先做整本教材翻译、论文搜索、综述、写作助手、全库管理。不宣称英语以外语言都具有相同离线能力。

## 3. 三种终端各自何种核心闭环才算有意义

### Android（含Fold5）：跨App救援有机会，但不是默认赢家
1. 正常读原App时，不放段落隐形热区、不抢翻页/长按。
2. 用户明确唤起，合法有效会话中取干净当前帧；第一次/新会话授权成本明示。
3. 自有静态面板按段渐进给出至少一段真实译文，不要求在不可选原文上选字；点面板目标段可优先译。可核对冻结截图/原文，注明“本次截图”。
4. 关闭回阅读，下一次取新帧；翻页/旋转/折叠后不把旧坐标贴回源App，不承诺源App暂停。
5. 仅用户选择保存时留原文出处片段与译文；其他默认临时。隐私、失败/黑屏、会话结束可控。

**成功条件**：实际比Fold5系统Circle更适合长段理解/回位/追溯，否则该路径只配做附属，主线转合法文件精读。内屏可并排原文截图/辅助，外屏单列；“屏大所以一定双栏”不成立。当前悬浮窗菜单可保留作明确入口，但入口热区也必须显式、最小范围，不假装完全没有占用。

### iPhone：轻量捕获/片段精读；27+捕屏先验证再立卖点
1. 分享文字/截图（链接无正文则明确提示）→本地Vision→自有片段精读页。
2. 译文/解释与冻结原文对应，关闭/分享完成后回原阅读；保留选定片段，可续看而不必反复复制。
3. iOS27+ ScreenCaptureKit如果定向补读与真机过关，可试“明确捕获当前页→自有结果”便利入口；它不是跨App可交互文本浮窗。低版本图片/分享不应被宣称同成本体验。

**必须承认**：反复截每页不能算连续小说阅读解决。iPhone如果胜不过Reader/Live Text且没有跨次价值，允许只作捕获/续读伴随端、延后独立发布，而不是为双端对称硬留PiP。

### iPad：原文锚定的PDF精读（有条件，不是宣布已实现）
1. 文件/分享打开合法PDF，不强迫迁整库/注册云服务。
2. 原页码与版式保留；文字页提取/选区、扫描页渲染后OCR，两者接同一段落对象，段序可核对。
3. 卡住点段出译/术语解释；宽度足够才旁栏，竖屏/窄窗不挤小字；翻译与AI推断分层。
4. 关辅助仍停在同页同位置；选定笔记附来源/页/原文再导出或复看。缓存缺失允许无网读原文。

**关键投入边界**：不是重造Zotero/Goodnotes。先证明一份论文20分钟读得顺；若PDF渲染、批注/目录缺失导致迁移不愿意，则降为分享片段伴随工具。若用户确需长文上下文，轻截图旁路也不能嘴上算成功。iPad是否首发与代码近期可补程度/受试者设备决定，不因为“苹果没悬浮”就认定无意义。

## 4. 当前代码：可复用资产≠已交付目标

| 资产（事实包） | 可以复用 | 缺口/不可外推 |
|---|---|---|
| TXT/EPUB/DOCX抽文、Flutter书架/阅读 | 合法文字书、短文任务、原文选区UI | 不能替代论文PDF原版式；图片EPUB无正文失败；目录资产有打包疑点 |
| Syncfusion PDF选区 | 文本PDF手动选区的现有入口 | 没有PDF整文抽取分支；扫描页没有PDF内部OCR，用户恰好最关心的问题未覆盖 |
| Android ML Kit / iOS Vision | 本地OCR与段落模型 | 多栏/公式/页码锚需真实材料；掩膜单测不能证明无自读。更优流程应先避免捕获自家UI，而非不停补像素遮罩 |
| Android投影/浮窗 | 许可后的新帧捕获、明确入口/自有面板基础 | 捕获授权/旋转/会话生命周期、面板前干净截图未真机证；当前隐形热区手势不可靠 |
| iOS分享扩展 | 图片/文字低权限入口 | URL无正文失败；文档文件输入、持久页锚是否统一未知 |
| iOS ScreenCaptureKit/PiP/Live Activity | 27+捕获可能是有效公开API资产；输出组件可参考 | 16+声明错误；可达/编译/版本门槛未知；PiP视频字卡不是可交互阅读器，也未证明审核与阅读价值 |
| 段缓存/同意开关 | 撤销后离线已存结果、避免重复请求的基础 | 本轮未跑测试/抓包；跨端/原生与Flutter缓存是否同源、原文锚和请求ID是否绑定未知 |
| deepseek-chat代理 | 可复用传输和同意框架 | 写死型号/代理未证实真实后端；协作讨论升级不等于App升级。无预算/计费UI，云留存未知是发布信任缺口 |
| 词汇/固定阶梯复习 | 可作为可选附属，英语离线兜底 | 不应因已实现变首页/战略；不是完整SM-2，其他语言不等于离线全能 |

补充：最新远端产品树在未合并PR而非main，讨论与后续验收要钉SHA；PR只改Android增量，不得说iOS已经随最新PR改好。没有任何这轮真机/运行通过证据。

## 5. 必须放弃/暂停的路线

**必须放弃作为承诺**
- 透明热区在ACTION_DOWN吃到事件后，靠flags/slop保证同一次手势无缝交还源App。测试“未打开卡片”≠“原阅读器已翻页”。
- 一切不可选内容都能无感原位点译；受保护内容绕过；无提示永久捕屏。
- PiP就是苹果版Android可点文本覆盖；Live Activity可承载整篇精读；两端必须功能镜像。
- 用源码存在/测试文件存在/旧TestFlight叙述当真实功能验收。

**暂停加码，等证据再恢复**
- iOS PiP译文视频方案：不因技术能画字就值得读，需可读性/控制/功耗/审核专项；不从技术边界直接判“必违规”。
- 原文坐标锚实时漂浮、自动持续全文翻译/翻页、更多洗色标记/装饰。
- 全文AI聊天、全库同步、复杂复习、多模型设置、论文搜索与写作；先完成一份文档读下去。

## 6. 可证伪差异化，不拿“品味”免验证

H1 阅读连续性：同材料/理解难度下，语渡比最佳系统/竞品降低中断或回找时间，理解不降。若只比复制粘贴快、不胜系统，不能立核心卖点。
H2 原文可信：用户能快速核对译文所在段/页，察觉OCR/解释错误，不把解释错认作者原话。若定位错和多栏漏读频繁，则信任主张失败。
H3 有选择的帮助：多数任务只要几段，不必等整页/整本；如果受试者普遍想要完整中文交付，应承认更适合整文件翻译，而不是强迫精读价值观。
H4 迁移值得：iPad用户愿为这套辅助在语渡读论文；若因批注/渲染/文献库迁移拒绝，应缩伴随端，不重造大阅读器。
H5 小说救援：不可选字读者能接受明确唤起/静态页；若重复唤起比系统更烦，则该场景不能作为主打，即使OCR准确。
H6 美感功能化：安静原文、合理行长、稳定排版使20分钟任务更舒适且少错点；若只有预览图好看、窄屏字太小/流式跳动，则未达产品要求。

## 7. 拟议验收（不是现测，不能包装为留存/PMF）

### 先技术门槛
- 发布阻断：不支持系统版本不显示可用；权限拒绝/保护黑屏不展示猜译；截图/文档ID、页、段不串；正常阅读触摸误抢0。
- 24份合法固定集（数字PDF/扫描教材/不可选字屏幕各8）；Fold5外内屏/折叠旋转、iPhone支持与不支持27、iPad宽窄窗口；明确区分系统版本与AI硬件条件。
- 支持输入闭环≥95%；原位恢复≥95%；高风险否定/数值/公式引用/OCR栏序人工审查，不能只均分。
- 正常网络冷缓存权限就绪首段有效译文p50≤3秒/p95≤8秒；首次授权另列总时间；骨架与吐出半个字不算收益。
- 必测失效：源App翻页/自动滚动、来电/切App、锁屏、旋转折叠、新会话授权、取消与AI同意撤销；不再请求缺段且旧结果标清。

### 再真实收益
- 12–18名学生、平衡交叉次序、真实论文/教材，小说另分层；至少20分钟原文任务，不只表演一次翻译。
- 对照Circle、Apple Reader/Live Text、最相关沉浸式PDF/Reader/SciSpace，不能全用弱基线。
- 拟议理解不劣最佳基线，中断或耗时至少一项改善25%；8/12无引导选语渡完成第二任务。仅探索去留，不假称统计胜出。
- 两周观察真实有阅读机会的独立日自发使用及弃用原因；不能把翻译次数/停留时长当价值。成本按有用闭环、缓存/失败重试计算；价格与支付意愿须另测，不先许诺无限。

## 8. 跨模型争议清单（要求明确站队而非互相附和）

1. 首发到底选文件精读还是跨App单页救援？如果系统已相当好，我们愿意停止哪条主线？
2. 学术主场景是来自用户证据还是我们偏好？需要什么行为观察才能排除小说阅读其实更重要？
3. 单页截图丢跨页语境，能否承担学术精读主线？要补多少阅读器能力才不劣Zotero，投入是否值得？
4. iPad主力/iPhone轻入口是合理差异还是替缺口找借口？iPhone独立成功的最小结果是什么？
5. iOS27新ScreenCaptureKit改变多少结论？哪些是捕获可行、哪些仍是PiP/交互/审核未知？不准再以“苹果永远不能”或“已有代码就能”回答。
6. Android若与Circle相比只能多存一个词/换DeepSeek，是否足以安装/付费？如果不足，明确砍或换定位。
7. “原文优先”会不会违背用户只是想看懂剧情/完成作业的真实目标？何种数据能推翻这个定位？
8. 词汇复习是否真带来持续使用，还是当前已写代码的沉没成本？若用户不存词，敢不敢从主导航移走？
9. 三个绝对品味门槛是什么，愿砍哪些功能保它们？不能答“都要”。
10. 下一步最小要补的技术证据与用户证据各是什么？哪些失败直接停，不再换一套浮层术语继续？

结语：我的第一轮偏向“原文可追溯的按需精读”，而非全App翻译；但必须接受强基线证伪。两端捕获不同不妨碍共同结果，iOS27新增API也不自动创造产品意义。
