# 语渡 DS 第1轮明确补救：真实完成（独立意见，不是最终产品定案）

## 1. 执行结果

本次为协调方明确安排的改变输出上限补救，不是自动原参重试。**恰好一次官方POST已成功完成：HTTP200、finish_reason=stop、最终正文非空6267字符。** 上次12000上限截断与本次结果分开保存；没有续写或额外生成。无充值、代码更改、外部联系。

- 请求/返回model：`deepseek-flash` / `deepseek-flash`。返回别名不证明底层权重版本。
- 实际配置：`thinking={"type":"enabled"}`、`reasoning_effort=max`、`max_tokens=32000`，无tools/搜索/文件解析等服务。没有改为high或关闭thinking。
- response id：`49b622fd-8b2f-442a-ac77-28f01916635d`。
- 开始：2026-11-23T13:50:54.686140+08:00；结束：2026-11-23T13:52:33.285139+08:00（Macau UTC+8）。
- 延迟：98599ms。
- usage：输入**29712**、生成**13401**、总计**43113**；cache hit0/miss29712。
- reasoning确实存在：**10026 tokens >0**，41443字符；不提供其原文。最终回答非空，6267字符，finish=stop。
- request SHA256：`dcb245f734408572d526e120daa62308587f94eb6e22d57f5dd92f306023a0d6`。
- user prompt SHA256：`58c86d6f0240940b9c3656190b866e973e8a9de29d11721a8d6d973b5595f0a6`。

## 2. 真正DS正文的摘要与主要分歧

下列是本次**最终content**的摘要，不来自上次或本次内部reasoning，不表示执行者/用户已定案。

1. **共同核心候选**：主动取入当前一页/一段→本机抽文/OCR→可核对、原文优先的译释→回读/片段复用；不是持续覆盖所有App的通用翻译器。它认为导入/主动取入精读应成为共同主线。
2. **Android取舍**：跨App不可选字救援降为显式、单页、单次、可失败的辅助入口；反对继续与导入精读作为平级旗舰A/B。理由是触摸所有权、录屏/overlay权限与会话成本，且Circle已有强系统路径。
3. **iPhone/iPad差异**：iPhone先做分享/截图/文件的短片段理解与返回，不先称旗舰；iPad可验证原文精读，但反对直接扩成完整PDF/文献工作台，先证明片段理解增量，自建阅读器不达基础质量就缩回片段页。
4. **竞争与停止线**：OCR/模型开关/整屏翻译不是差异化；原文锚定、准确回位、出处复用仅是待证机会，不能称不可替代性已成立。若不优于匹配的Circle/Apple Reader/成熟文档工具，就停止该主打。
5. **核心/后置/砍掉的独立建议**：核心窄闭环；连续捕屏/自动翻页、iOS27流、全书扫描OCR、全库同步、复习扩张等后置；不承诺所有App无感选字、透明全屏既收触摸又无损透传、绕保护、任意书通读、两端镜像。
6. **与审计旧结论分歧**：接受新源码的canImport/iOS27原生守卫，不再指控完全无版本保护；缺口在Dart入口把任意iOS视为支持、准备页启动成功不等于捕获可用，以及无该SHA的Xcode27构建/真机通过。无broadcast target不否定27路径；缺用途键应核验而非直接判非法。

DS给出的95%完成率、3/8秒延迟、25%任务改进等都是**待pilot校准的讨论门槛**，不是行业事实/已测成绩。没有用户、市场、真机或PMF验证；不能把这份书面判词当最终产品定案。

## 3. 执行者官方核验与对DS的校正（不混成DS原话）

- 本次实际输入已包括Apple Framework、SCStream、SCContentFilter独立iOS/iPadOS27+ metadata和官方完整iOS整屏/后台流示例，不是只据picker存在推论全部捕获能力。仍不赋予任意跨App触摸、可交互浮层或受保护像素读取权。
- 新源码补证已核：16569字节，SHA256=`ff472a48cfdf1db70b5573e1acc9b1bc0e3f8e5c83a9c93cc2f70ddb418b4e0f`。原生已有iOS27保护；deployment15.5+弱链≠15.5可捕获；该SHA构建/真机未知。Dart把所有iOS设true与原生status支持字段未对齐是具体候选缺口。
- **DS正文末段有一处措辞需收紧**：它称Android `supportsLiveCapture`“依赖悬浮窗supported”。已提供源码`bool get supported => Platform.isAndroid; bool get supportsLiveCapture => supported || Platform.isIOS;`实际是平台布尔值，不是实时overlay授权检查。不能把getter=true解释为悬浮窗或MediaProjection权限已就绪；入口语义问题仍可研究，但须纠正其依据。
- 缺`NSScreenCaptureUsageDescription`是新补证报告的源码事实；framework总述与iOS样例列项存在层次差异，应核查具体SDK/运行路径/用途要求，不直接断言必崩或非法。后台audio用途也需单独审查，不能当OCR保活许可。
- 其他工程事实是协调方给定SHA的审计原文，本执行者本轮没有重新读远端仓库或运行构建/测试。未因DS建议改代码。

## 4. 完整输入真实内联与hash

五份文件全文实际进入发送body，已从`request.json`提取证据块逐一重算hash，和发送快照一致。旧模型reasoning完全未作为输入。

| 输入 | SHA256 |
|---|---|
| code_audit（26752字节） | `4c2e41c68cdb547a897d576b4db081ec0a0f0b5dd4d7f07806f88485029ce3d2` |
| competition（24709字节） | `01e5b8cd79fd4d2d0c9ab429f8d14252ba0eeac1588f24e78a8b8336ddbe13d5` |
| platform（36057字节） | `50b080727e098c1c0d3b2f4f4fa22d75246738229ab728f8a3ced2e678be5ad4` |
| apple_official_supplement（3512字节） | `05c1cb0dbfac70c5cd076c45b6ca17b9cc3a789eeeb0930dbab49bf81637ada3` |
| ios_source_supplement（16569字节） | `ff472a48cfdf1db70b5573e1acc9b1bc0e3f8e5c83a9c93cc2f70ddb418b4e0f` |

原审计asset路径此前不可见，本次按要求使用上轮不可变`input-code_audit.md`，hash与最初源文件一致；竞品原共享路径仍存在且当前hash与快照一致，核验见`input-inclusion-verification.json`。保留审计自身源码摘录中的省略，不伪称完整仓库原文件。新增iOS补证已完整分页Read至末尾并核预期hash。

## 5. 预算、余额、实际usage估价（非账单）

公开Flash费率本轮再次读取：https://api-docs.deepseek.com/quick_start/pricing/ 。每百万token，空闲input miss $0.15/output $0.60；高峰$0.30/$1.20；CNY公开对应空闲¥1/¥4、高峰¥2/¥8。

精确发送消息111661个UTF-8字节；以122880输入token字节包络预算+32000最大全生成，不假设缓存：空闲US$0.037632/¥0.25088，高峰**US$0.075264/¥0.50176**，未达US$0.10停止门槛。注意这是保守字节代理预算，不是离线tokenizer实测；实际输入token以后端usage为准。

调用前13:50:42 Macau GET余额200：**¥8.61，可用**。调用后13:52:48 Macau GET仍显示**¥8.61，可用**。不能因显示未变判定免费或已结算，可能记账延迟，无单次已结算账单。

按实际usage估价：空闲 **US$0.0124974 / ¥0.083316**；高峰US$0.0249948 / ¥0.166632。本次13:50–13:52 Macau处于公开高峰9–12、14–18之外，按空闲估价。余额差不作为本次实付证明。此补救不含上轮截断的费用。

## 6. 工作文件

本报告：`/workspace/lingfer-product-strategy-20261123/deepseek-round1-retry.md`。
独立证据目录：`/workspace/lingfer-product-strategy-20261123/deepseek-round1-retry-evidence/`。

- `request.json`、`sent-user-prompt.md`：实际完整无密钥发送内容。
- `input-*.md`、`input-inclusion-verification.json`：五份完整输入快照及内联/hash核验。
- `meta.json`：真实model/HTTP/id/配置/usage/finish/延迟/正文非空检查。
- `answer.md`：本次DS最终正文，非内部reasoning。
- `response-sanitized.json`：响应结构，内部reasoning内容已替换标记。
- `preflight.json`、`pricing-usd.txt`、`balance-before.json`、`balance-after.json`：预算、费率、余额记录。

原始响应仅另作权限受限内部审计保存，不披露reasoning原文。无新设计图、无代码更改、无最终定案。后续等待协调方交叉讨论，不自动再次调用。

---

## 附录：本次真实DS最终正文（逐字保留，非执行者结论）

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