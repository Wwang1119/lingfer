**独立书面判词：窄核心可继续验证，不认可“双端任意跨App读屏翻译”为主线**

本评审只依据已内联事实包、源码摘录和官方补核，不代表真机验收或最终产品定案。结论先行：**语渡值得保留的共同核心，不是持续覆盖所有App的实时翻译，而是“用户主动取入当前阅读片段→本机抽文/OCR→按需给出可核对、原文优先的译释→回到原文或留存片段”。** 若必须在Android跨App不可选字救援与导入精读之间取舍，应以导入/主动取入精读为共同主线；跨App救援只能作为明确的单页、单次、可失败入口，不能与主线并列为旗舰承诺。

**1. 双端唯一共同核心与平台角色**

唯一可辩护的共同任务是：**读合法取得的外文论文、教材或书页时，卡住就取入一页/一段，在语渡内得到与当前来源对应、可回查原文的理解，然后继续阅读；收藏复习是附属能力。** 当前代码真正较完整的闭环是TXT/EPUB/DOCX及可选文字PDF在自有阅读器中的查词、翻译和复习；扫描版PDF、图片书、其他App不可选字内容并不在“抽出正文再排版”的闭环内。故不能把“任意书、任意App都能读”当作共同核心。

Android跨App救援的结构性成本很重：没有无障碍服务，只能走MediaProjection截帧加`TYPE_APPLICATION_OVERLAY`；用户先要悬浮窗权限，每次媒体投影会话还要系统同意，Android 14+一个MediaProjection token只能创建一次虚拟显示，锁屏/系统停止会终止，另需前台服务和通知。浮层还受`FLAG_NOT_TOUCHABLE`、Android 12+遮挡/受信窗口条件、宿主`HIDE_OVERLAY_WINDOWS`和`FLAG_SECURE`限制（A01—A03、P1—P2）。因此“透明浮层既接住选字又能无损透传滑动”没有可证契约：`ParagraphAnnotations.kt#L633-656`的作者注释直接承认，之后设置不可触/`FLAG_SLIPPERY`**不能证明**底层阅读器收到剩余滑动；测试只用假`WindowManager`断言旗标，不等同真机滚动。性能上还有取帧、ML Kit、OCR、翻译、去残影与陈旧帧处理成本，但本证据没有真实功耗/延迟数据，不能编造。

所以Android救援应降级为：**用户明确点“截取当前页”或“分享当前页”，冻结来源，一次一页，关闭回读；不承诺连续小说、任意滑动呼出、永不重授权。** Fold5内外屏、折叠/旋转/分屏必须实测；失败要显式停止。导入精读应优先，因为它绕开触摸归属和逐次授权，且与iPad/iPhone的共同产品语言一致。

iPhone与iPad不应镜像。iPhone适合“分享/截图/文件导入→短片段理解→返回”，是小屏捕获入口；Apple Reader/Live Text等系统路径很强，iPhone不应先当旗舰。iPad才有较合理的“原文精读工作台”角色：大屏、并排、页码/段落锚点、原文与译文/解释分层。但当前PDF阅读器只有Syncfusion选区回调，`book_text_service.dart`没有整本PDF抽文分支；iPad自建阅读器若不能达到成熟PDF阅读器的基础质量，就应缩成“分享片段精读页”，而不是重建文献库。iPad角色是候选，不是已有证据证明的胜势。

**2. 竞争价值：有机会的点与没有证据的点**

Circle to Search已有整屏翻译及滚动/切App翻译说明；Apple当前Reader在满足iOS版本与Apple Intelligence条件下可跨App阅读、翻译；Live Text、Visual Intelligence、沉浸式翻译、DeepL文件翻译、Readwise和SciSpace分别覆盖截图、双语PDF、文件翻译、上下文查词和论文问答。由此，**OCR本身、模型开关、整屏译文都不是差异化**；把“跨App”当Android护城河也不成立。

有机会但尚未证明的不可替代价值是：面向中文学生的**原文锚定、可核对出处、低打断、准确回位、术语/页码/段落连续性**，以及明确区分“作者原文、翻译、模型解释”。这比“再做一个全文翻译器”更窄、更可验证。若语渡能让用户读懂后继续原文，并找回“哪篇、哪页、哪段、当时怎么译”，才可能与系统翻译和阅读器形成差异。

目前没有证据支持：翻译质量胜过DeepL；用户愿意为翻译重建书库；学生有高频刚需或高留存；iPad自建阅读器体验达标；iOS 27屏幕捕获在目标设备、地区、审核与真机上可用；ML Kit/Vision在真实截图上的准确率与残影表现；Android救援比Circle更低打断。以上只能作为待证假设。系统Reader的“任何App”是系统特权，不等于语渡拿到同样API。

**3. 平台取舍与对事实包建议的修正**

**核心候选（双端）**：合法文件、分享文本/图片或用户主动截取的当前页进入语渡；本机抽文/OCR；原文优先的段落译释与词义；来源匹配、取消恢复、错误重试、片段留存。文字书和可选文字PDF优先，扫描页只按页OCR，不承诺整本自动还原。

**iPad候选**：窄化为PDF/教材的原文精读工作台；保留版式、页码、并排或单列辅助、原文/译文/解释分层；不先做全格式书库、全库同步和Zotero双向整合。**iPhone候选**：分享/截图/文件的短片段捕获与回读；iOS 27屏幕流只作为受限实验入口，先不承诺旗舰。**Android候选**：导入精读为主；跨App救援做显式单页捕获，不做连续透明浮层；若同一论文的任务中救援不能在时间、正确性和打断上胜出，就退回辅助入口。

**后置**：扫描PDF全书OCR、连续捕屏/自动翻页、iOS 27跨App流、Zotero全库同步、跨设备全文库、多格式批处理、长聊天/知识图谱、词卡复习扩张、模型切换/BYOK。**砍掉或不承诺**：所有App无感划词、透明全屏既选字又不拦触摸、任意书可读、一次授权永久有效、绕DRM/截图保护、伪装残障工具、重放手势到源App、iOS与Android功能镜像、未经盲测称翻译胜DeepL、无来源万能论文聊天。

我反对或修正事实包的主要点是：第一，不能把Android跨App救援继续当作与导入精读平级的A/B主线；代码已写不等于值得旗舰化。第二，竞品包里的iPad“完整精读工作台”过宽，会直接撞上成熟PDF/文献工具，应先证明片段理解增量。第三，“一次一页救援”方向可保留，但必须去掉常驻浮层和连续覆盖幻想。第四，接受最新iOS补证：不能再指控“原生完全无版本保护”；无broadcast target不否定官方27路径；缺`NSScreenCaptureUsageDescription`不能直接宣布非法。第五，也不能反过来把官方27示例当作语渡已编译、已真机可用或已可跨App交互。

**4. `54ffd35`的具体源码差距与四层区分**

基线为PR head `54ffd35e205e3e8fd7ad18e1310af13333487f1d`，未合并；PR相对base主要新增Android浮层，iOS/Flutter无diff。以下四层必须分开：

| 层次 | iOS | Android |
|---|---|---|
| 已有条件分支 | 有`#if canImport(ScreenCaptureKit)`、`@available(iOS 27)`和运行时守卫 | 有MediaProjection、悬浮窗、ML Kit及浮层分支 |
| API可行 | 官方`SCContentSharingPicker`/`SCStream`/`SCContentFilter`为iOS 27+；完整官方示例为iOS 27+/Xcode 27+，支持用户选择整屏与后台`screen-capture` | MediaProjection/overlay API存在，但受同意、token单次、透明度/受信窗口、宿主屏蔽、`FLAG_SECURE`约束 |
| 已编译 | 无`xcodebuild`、无Xcode 27编译证据；Linux审计不能证明 | 本证据未见构建/仪器测试执行证据 |
| 真机可用 | 无iPhone/iPad真机picker、帧、PiP、后台、性能证据 | 无Fold5等真机滚动/触摸/OC​​R/功耗证据 |

iOS源码确实已有：`LiveScreenCapture.swift#L1-13`的import/`canImport`；`#L189-194`的`supported`仅在可import且运行时iOS 27返回true；`#L323-357`的`start()`有iOS 27守卫，不可import时给出提示；`#L1324-1377`的`@available(iOS 27)`类、`SCContentSharingPicker.present()`、`SCStream.startCapture()`及回调。16.0/16.2分支出现在Vision、Live Activity等，不是捕获路径；把弱链接或deployment 15.5当作15.5可捕获是错误。Runner部署目标15.5、`project.pbxproj#L1064-1067`及`#L1144-1148`弱链接，只说明可规划旧系统安装，不证明捕获API在15.5或16可用。官方完整示例支持的是27+用户主动选择整屏，不提供任意跨App触摸、坐标浮层、可交互覆盖或绕过保护；但无ReplayKit broadcast target本身不是27路径不成立的证据。

真正的入口缺口在Dart：`lib/features/companion/screen_reader_bridge.dart#L14-16`把所有iOS都标成`supportsLiveCapture`；`ShareStatePlugin.swift#L28-32`的`start`只打开准备页并立即返回true；按钮在`#L1474/1512/1521`才调用`session.start()`，版本拒绝发生在用户点击之后。这很可能会让不支持iOS 27的用户看到可开启入口，属于需修正的误导性可用性声明。应读取原生`status()["supported"]`并在入口前禁用或标注“不支持”，不能把准备页当成已支持。

`Info.plist#L89-93`有`UIBackgroundModes: screen-capture/audio`，但全仓缺`NSScreenCaptureUsageDescription`；Runner entitlements也无屏幕捕获专用键。Framework总述要求该用途描述，具体iOS示例本轮未列该键，故缺键是源码事实，不能仅凭缺键宣布非法或必然被拒；但它是构建、运行时权限和审核前必须核查的缺口。`audio`背景模式也需单独说明用途，不能当作OCR免费保活。无Xcode 27编译和真机通过证据，是本SHA最实质的验证缺口。

Android侧，`MainActivity.kt#L50-59`显示先查悬浮窗再发`createScreenCaptureIntent`；`ParagraphAnnotations.kt#L633-656`显示旗标操作不等于底层滚动成功；`#L564-568`的`hide()`只拆除洗色与热区。`NativePanelUiInstrumentation.kt`/`ParagraphAnnotationsTest.kt`的假`WindowManager`只能证明旗标和规则，不证明真实阅读器收到滑动，也不证明ML Kit不会读到自身残留。PDF侧，`book_text_service.dart`没有整本PDF抽文分支，`pdf_reader_page.dart#L49-64`只在用户选出非空文字后打开面板；因此iPad“整本精读”仍是候选而非现有能力。`supportsLiveCapture`在Android依赖的是悬浮窗`supported`，并不等于媒体投影已授权，入口语义同样应收紧。

**5. 可证伪验收、强基线与停止条件**

以下阈值均为**讨论提案，不是行业事实**；先做小样本预注册，再决定是否采用。

固定合法样本建议24份：数字双栏PDF、脚注/公式PDF、扫描教材、图片/漫画、不可选字网页/小说、受保护负例；覆盖Fold5内外屏与非三星Android、iPhone 27及非27、M系iPad。每条路径与“用户当前最强系统路径”配对随机：Android对Circle/Google Translate/系统截图，iOS对Apple Reader/Live Text/分享，文档任务再加沉浸式PDF、DeepL、Readwise、SciSpace中匹配者；不得用复制粘贴弱基线。

成功必须同时满足：目标页/段匹配当前来源、语言与阅读顺序正确、原文可核对、结果不是骨架、返回不丢位置；取消、拒绝授权、超时单列入漏斗，不能从分母消失。初始提案可设：支持样本完成率≥95%；跨页陈旧结果、正常阅读误抢触摸、受保护内容越权上传各“观测到0次”；首段有效结果冷启动p50≤3秒、p95≤8秒；返回原位≥95%；用户可见操作≤2次（首次系统授权单列）；相较强基线，理解不劣，任务时间或中断至少一项改善≥25%。这些数字均需pilot校准，不能包装成已验证指标。

OCR按CER/WER、阅读顺序、数字/专名和下游人工盲评计，不能用模型自评或OCR confidence代替。资源记录CPU、内存、耗电/温升、帧积压、上传字节和缓存寿命；Android另记每次会话授权、锁屏/停止、尺寸变化和浮层自污染；iOS另记picker取消、27运行时、PiP/后台失败和扩展终止。12—18名学生只作探索信号，声称“8/12第二任务主动选语渡”也必须标明非统计胜出。

停止条件：第一，固定样本无增量覆盖，或时间/打断不优于最强系统路径，则停止跨App救援主打，保留导入或单页入口。第二，出现任何正常阅读误抢触摸、跨页陈旧结果冒充当前结果、受保护内容绕过或静默上传，立即阻断相关发布。第三，iOS 27入口在目标SDK无编译证据、无真机通过，或Flutter入口仍对非27系统显示可用，则隐藏该能力，不作为卖点。第四，PDF导入在页码、版式、目录、批注、导出明显退步，且用户两周内没有真实导入行为，则砍掉自建完整阅读器，降为分享片段页。第五，平板/手机样本显示用户只把它当一次性OCR面板、无回位或复用价值，则不继续以“精读工作台”叙事。上述均为条件化停止线，不是最终产品定案。

**总判**：**窄核心有条件继续；双端通用跨App翻译、透明浮层手势主线和iOS/Android功能镜像均不应保留。** 先证明“主动取入一页/一段→原文锚定理解→回读与复用”的增量，再决定Android救援、iPhone捕获或iPad精读哪一个值得产品化；在无编译、无真机、无强基线用户证据前，代码存在只能算候选实现，不能算产品成立。