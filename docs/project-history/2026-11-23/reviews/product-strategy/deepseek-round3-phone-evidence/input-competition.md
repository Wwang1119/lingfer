# 语渡：竞争事实包与待验证产品裁决

查阅日期：2026-11-23，Asia/Macau（UTC+8）。Grok侧公开研究；不是四方最终共识，不含代码审计。
本轮未读仓库、未调用外部模型、未登录/购买/发消息、未创建Page。以下列出的来源均已本轮WebFetch成功读取正文。官方功能声明不等于本人真机实测；价格为网页美元标价，不是地区商店到手价。无用户数、留存或市场验证结论。

## 一、必须更新的竞争前提

- 不可选字→截图OCR→译一屏，不是空白：Circle to Search已有整屏翻译，当前Google帮助还写滚动/切App时翻译。不能把跨App本身当安卓护城河。
- “苹果不能理解其他App文字”不准确：当前iPhone/iPad手册的Accessibility Reader支持任意App阅读，在合适Apple Intelligence条件下可翻译。系统特权不等于开放给语渡同样API。
- 双语PDF/按段翻译/上下文词义/AI论文解释均有直接竞争。值得验证的不是模型数量，而是原文优先、低打断、准确回位、可追溯出处，让学生真正读下去。
- 论文/教材与商业小说App不能当同一个入口问题：前者常可合法取得文件；后者可能无法导出或截图。不能把“导入EPUB”当已解决用户的原App小说诉求。

## 二、7组直接相关竞品（官方声明，非实测）

### 1. Google Circle to Search / Lens / Translate

**流程/平台/文件**：兼容Android长按Home/导航手柄→圈选/点按，或Translate整屏→返回/下滑关闭；不依赖原App选字。当前帮助另写Translate→Scroll and translate，可随网页滚动/切App翻译；该段未给完整机型/地区矩阵，不能据此保证Fold5具有这项新功能。Samsung支持页将Z Fold5列在可通过更新使用Galaxy AI的机型里；Circle要求适配设备、Android14/OneUI6.1+、网络，Fold5地区/按钮/Google服务实际可用性需测。

iPhone/iPad的Lens则是打开Google App→Lens→Translate→拍照或选Screenshots/All images→翻整图/部分字；不是任意App实时悬浮。Android Translate的Camera→All Images支持已有图像、局部选文、原文开关/朗读；下载语言可离线相机翻译。屏幕/图片入口不是全文PDF语义导入。

**跨App边界/费用**：受保护/保密App可能不工作；可见屏幕不等于全章上下文/持久页码定位。帮助没有列订阅门槛，不由此承诺永久免费；Samsung另提醒第三方AI可能有费用。

**原文证据（以下均2026-11-23查阅）**：
- G1 https://support.google.com/android/answer/14508957?hl=en
  - “To translate your entire screen instantly ... tap Translate.”
  - “You can translate web pages and apps as you scroll.” / “scroll down a page or switch apps”
  - Google需为默认digital assistant且开启screen/app data。
- G2 https://www.samsung.com/us/support/answer/ANS10000753/
  - “An internet connection is required to use Circle to Search.”
  - “may not work in apps restricted from screen capture due to copyright or sensitive information”
  - 更新机型列表含“Z Fold5”。
- G3 https://support.google.com/websearch/answer/14516623?co=GENIE.Platform%3DiOS&hl=en
  - “Under ‘Screenshots’ or ‘All images’, choose a photo”
  - “Translate all texts” / “Translate partial texts”。
- G4 https://support.google.com/translate/answer/6142483?co=GENIE.Platform%3DAndroid&hl=en
  - “You can select sections of an image to translate.”
  - “To use camera translations offline, download the languages”。

**启示**：安卓不能只对比复制粘贴弱基线；要对比Circle的中断、理解、回位和长期复用价值。普通截图翻译面板可能没有独立安装意义。

### 2. Apple Translate / Live Text / Accessibility Reader / Visual Intelligence

**流程/平台**：支持App选字→Translate，可下载语言本地翻译。照片/视频/在线图片→Live Text→Translate；Live Text为iPhone XS/XR+、iOS15+和指定iPad/iPadOS15.1+，视频需16+。

当前iOS27/iPadOS27文档：预先开启Accessibility Reader→App中配置后的三击侧键/顶键/Home、控制中心或分享菜单→全屏读/听/调排版；Apple Intelligence可清理、摘要、翻译。AI部分iPhone需15Pro/ProMax或16及后续，iPad需mini A17Pro+或M1+；受语言/地区影响。这些条件不能套给普通Live Text。

屏幕Visual Intelligence：截图键→屏幕搜索/提问/摘要/朗读→保存/删截图。该页没列专用Translate按钮，不硬写为“一键屏幕翻译”；翻译证据来自Reader/Live Text。

**边界/费用**：系统“any app”不是对所有DRM、小说、双栏公式的质量保证，也不等于第三方拿到任意App覆盖/读取权限。AI有设备/地区/语言和可能用量限制，部分服务器功能未来付费扩展，不承诺永久无限免费。澳门所在地不能自动证明账号/设备有全部AI，中国大陆可用性需另核。

**证据**：
- A1 https://support.apple.com/guide/iphone/translate-text-in-apps-iphab4dcff1d/ios
  - “supported third-party apps” / “Select the text ... then tap Translate.”
- A2 https://support.apple.com/en-us/120004 （发布2026-05-01）
  - “photos, videos, and images you find online” / “Tap the Live Text button. Tap Translate.”
- A3 https://support.apple.com/guide/iphone/read-listen-text-apps-accessibility-reader-iph406a46ab8/ios
  - “You can use Accessibility Reader with any app on your iPhone.”
  - “triple-click the side button” / “Translate text” / “View Original”。
- A4 https://support.apple.com/guide/ipad/read-listen-text-apps-accessibility-reader-ipadb84a63c6/ipados
  - “any app on your iPad” / “iPadOS 27 or later”
  - “iPad mini (A17 Pro or later) and iPad models with M1 or later”。
- A5 https://support.apple.com/guide/iphone/learn-iphone-screen-visual-intelligence-emvqp5vyxukx/ios
  - “press the same buttons you use to take a screenshot” / “ask a question about what’s onscreen”。

**启示**：苹果意义不是“终于能翻译”，而是原文锚定、精读连续性、质量和审美超越系统。iPad长读与iPhone捕获/短读可分工，不该仅缩放同一布局。

### 3. 沉浸式翻译

**流程/文件/平台**：网页按段双语、多个翻译服务、PDF/TXT/字幕和双语电子书导出。iOS Safari启用扩展/网站权限，Android有预装扩展的浏览器或支持扩展浏览器；页面内浮动按钮不是原生小说App全局悬浮。
PDF免费为标准非扫描文件；PDF Pro支持扫描、公式识别、逐段双语、多栏转单栏。在线PDF扩展进入，本地或Pro页面上传。需要可获得内容，不证明能导入商业DRM书。

**免费/收费**：基础扩展/非扫描PDF可免费；复杂PDF与高级模型额度付费。官方协议列Pro $14.99/月、$119.88/年；Max $39.99/月、$239.88/年，实际权益/地区价格仍以应用为准。

**证据**：
- I1 https://immersivetranslate.com/en/docs/
  - “Paragraphs are considered the smallest unit in the design concept”
  - “iOS Safari, Android Kiwi Browser and other mobile browsers”
  - “Android Browser APK ... comes pre-installed with the ... extension”。
- I2 https://immersivetranslate.com/en/docs/features/pdf/
  - “free version only supports standard PDF documents (non-scanned)”
  - “scanned versions, formula recognition” / “Multi-column content is automatically reformatted into single columns.”
- I3 https://immersivetranslate.com/en/docs/MEMBERSHIP-TERMS/ （更新2026-08-07）
  - 上列四价格；“Specific benefits are subject to real-time display within the application.”

**启示**：双语+OCR+模型开关不是差异化。可研究中文学生原文精读、少翻即懂、跨次出处与术语一致性，但不能假设对手做不到。

### 4. DeepL

**流程/平台/文件**：iPhone/iPad OS17+、Android8+。文字、相机图像、文件翻译。文件帮助26.7分支：登录账户→File→选.pdf/.docx/.ppt→Translate file→分享/打开；26.6旧分支仍为抽文字到输入框，不能混写体验。移动文件翻译不支持glossary，不能搬用桌面/网页的全部格式/批量/术语表能力。

**免费/收费**：账户可文件翻译，按月文件配额。文件格式页免费账户PDF5MB/10万字符，免费译文文件不可编辑；Pro提升上限/可编辑。本轮未获地区金额/明确月文件数，不猜。Academy的“anything on your screen”归在desktop apps标题下，不是手机浮层证据。

**证据**：
- D1 https://support.deepl.com/hc/en-us/articles/4408409154322-Translate-files-on-mobile
  - “Required: DeepL account” / “Each plan includes a set number of file translations per month.”
  - “The glossary feature is not supported for file translation in the mobile apps.”
- D2 https://support.deepl.com/hc/en-us/articles/360020582359-File-formats
  - “your translated files will not be editable” （无订阅账户）；免费PDF5MB/100,000 characters表。
- D3 https://support.deepl.com/hc/en-us/articles/360020662260-DeepL-mobile-apps
  - “iPhone and iPad with OS 17 or later” / Android “OS 8.0 or later”。
- D4 https://www.deepl.com/en/academy/deepl-mobile-app
  - 手机“Translate text, images, and files”；屏幕翻译文案在下一节desktop apps。

**启示**：不要未经盲测称翻译优于DeepL。如果用户只要交一份中文文件，整文件翻译更直达；语渡应证明“继续读原文”的额外价值。

### 5. Readwise Reader

**流程/平台/文件**：Web、iPhone/iPad、Android（含Android墨水屏）、Mac/Windows。系统分享文章/文件或库内+上传PDF/EPUB/Markdown等，多数上传限500MB。商业书必须能取得DRM-free EPUB，否则不能导入。
移动阅读选1–3词→Quick Lookup底部面板Define/上下文Lookup/Translate；需Ghostreader与网络，不用写prompt。默认不自动塞笔记，选Highlight才保存。长段走Ghostreader prompts。库级Global Ghostreader明确为Web/desktop，不能当手机同能力。离线缓存阅读不等于离线AI。

**免费/收费**：FAQ当前Reader+Highlights年付折$9.99/月，月付$12.99/月；默认AI随订阅，更高模型/部分自动处理需自己的API key。本轮未核试用天数，不写。

**证据**：
- R1 https://docs.readwise.io/reader/docs/faqs/adding-new-content
  - “PDFs, EPUBs, Markdown, and OPML”
  - 无“DRM-free EPUB file”则“you won't be able to import that book”。
- R2 https://docs.readwise.io/reader/guides/ghostreader/quick-lookup
  - “1-3 words” / “explains your selection inline”
  - “won't clutter your notebook unless you want to keep it”。
- R3 https://docs.readwise.io/reader/docs/faqs
  - 上列平台/离线/两项价格。
- R4 https://docs.readwise.io/reader/docs/faqs/ghostreader
  - “library-wide AI experience on web and desktop”；默认AI含订阅，更高模型需key。

**启示**：上下文查词、存词条、阅读进度已有成熟体验。学习“不查不出现、默认不存所有东西”的克制，不必做大而全稍后读副本。

### 6. Zotero

**流程/平台/文件**：官方iPhone/iPad/Android有库同步、PDF读/高亮/文字/图像/墨迹批注；iOS分享保存及引用生成；Android分享URL/DOI等标识符、PDF元数据。Android页明示EPUB/snapshot“coming soon”，自动下载论文PDF当前限无需登录能获得的文件。桌面插件翻译不能外推为官方移动翻译。
回电脑可把PDF批注纳入Zotero笔记，带活动引用进入文字处理器或导出Markdown。

**免费/收费**：不要把本地读/管理与文件云空间混淆。Storage 300MB免费、2GB $20/年、6GB $60/年、无限$120/年；此处付的是附件同步容量。所读移动文档未列跨App翻译/AI，不据此断言整个第三方生态从无相关能力。

**证据**：
- Z1 https://www.zotero.org/support/ios
  - “Read PDFs and add highlight, note, image, and ink annotations”
  - “active Zotero citations or export them to Markdown”。
- Z2 https://www.zotero.org/support/android
  - “EPUB/snapshot support coming soon”
  - “PDFs accessible without a login due to Android limitations”。
- Z3 https://www.zotero.org/storage/
  - 300MB Free与上列容量价格。

**启示**：别逼学生为翻译重建文献库。先文件/分享接入、带出处导出；是否做双向Zotero同步由代码成本和用户需求决定，不把候选集成当已存在。

### 7. SciSpace

**流程/平台/文件**：Chat PDF上传→问答/摘要/高亮解释→文内引用；宣传75+语言、数学/表格/图形解释、笔记、多PDF。这些不是本轮准确率实测。Mobile页证明移动产品，但Fetch中Android/iOS支持只是折叠问题没呈现答案/商店链接，故不声称已逐平台完整验证原生功能。也没有任意小说App悬浮证据。

**免费/收费冲突**：Chat PDF顶部“free tier”，FAQ却说无订阅/隐藏费；Mobile写“free ... for a limited period”。Pricing正文有Premium/credits FAQ，却未解析出具体价格/额度。只可说有免费入口与付费产品，不能许诺无限免费或用比较文章价格填空。

**证据**：
- S1 https://scispace.com/chat-pdf
  - “Upload any PDF ... citation-linked answers ... free tier”
  - “Highlighted text explanations” / “75+ languages”。
- S2 https://scispace.com/mobile-app
  - “completely free to use for a limited period of time”。
- S3 https://scispace.com/pricing
  - “end-to-end platform for discovering, analyzing, and writing scientific literature”；credits等FAQ。

**启示**：万能论文聊天已拥挤，不能以一个摘要框称成功。精读定位应让解释与原文可核对，明确作者原话/翻译/模型推断。

## 三、平台约束：事实与设计推断分开

### Android / Fold5
- MediaProjection每个session要求同意，Android14+一个token只创建一次virtual display。不是每帧都重授权，也不是首次一次永久授权。有效会话内可采后续帧，锁屏/用户停止/进程死亡等失效；Android15 QPR1+明显状态芯片且锁屏自动停止。
- Android14单App分享不含系统UI；旋转/折叠/分屏要处理捕获大小和坐标变化，旧锚不准就废弃。
- FLAG_SECURE使截图受限/空白；HIDE_OVERLAY_WINDOWS能阻止其他App覆盖。授权不等于可以绕过源App保护。
- Accessibility截图是另一API路径，设置里必须用户明确开启；普通学生翻译器不能假装残障辅助工具。Play对非辅助工具要求醒目独立披露、积极同意、申报，不代表一定通过。
- 未证明小窗口按下再扩窗可跨原边界接住完整拖选，不把示意图当技术结论；透明全屏监听也不能凭空既接手势又不拦原文操作。

### iPhone / iPad
- Share扩展由host响应用户选择并提供内容context，不是读取其他App UI/文库的通行证。可稳妥规划主动分享文本/文件/截图/链接、自有阅读器、Safari浏览范围。
- iPad并排多任务可设计，但不叫任意App原文实时定位覆盖。
- 不从旧扩展文档推导“任何录屏都不可能”；只是ReplayKit/画中画/系统Reader特权不能未经公开API/审核/真机验证就包装成第三方通用交互翻译。若代码涉及，要专项审计。
- App Review要求公共API和适当用途；记录屏幕/活动要明确同意与可见/可听指示，个人数据传第三方AI要披露并明确许可。文件/截图可含身份及未发表论文，不默认全传云。

**本节官方证据（均2026-11-23查阅）**：
- P1 https://developer.android.com/media/grow/media-projection
  - “request user consent before each media projection session” / “A session is a single call to createVirtualDisplay().”
  - “screen projection automatically stops when the device screen is locked.” / onCapturedContentResize()。
- P2 https://developer.android.com/security/fraud-prevention/activities
  - FLAG_SECURE “not to allow screenshots”；HIDE_OVERLAY_WINDOWS “opt-out of having application overlays drawn over it”。
- P3 https://support.google.com/googleplay/android-developer/answer/10964491?hl=en
  - 普通工具不符合isAccessibilityTool；独立披露/主动同意/申报要求。
- P4 https://developer.android.com/reference/android/accessibilityservice/AccessibilityService#takeScreenshot(int,%20java.util.concurrent.Executor,%20android.accessibilityservice.AccessibilityService.TakeScreenshotCallback)
  - “triggered exclusively by the user explicitly turning the service on in device settings.”
- P5 https://developer.apple.com/library/archive/documentation/General/Conceptual/ExtensibilityPG/ExtensionOverview.html
  - “A host app defines the context provided to the extension” / “uses the items it received in the host app’s request”。归档文档仅支持扩展边界，不外推2026所有API。
- P6 https://developer.apple.com/app-store/review/guidelines/ （更新2026-10-16）
  - 2.5.1公共API；2.5.14记录活动明确许可/指示；5.1.2(i)个人数据分享“including with third-party AI ... obtain explicit permission”。

## 四、Grok侧暂拟定位（等代码与三模型意见，不是最终决定）

**共同结果**：学生读外语论文/教材/书籍，卡住时不丢原文位置地理解，随后继续原文；需要时找回哪篇/哪页/哪段/当时译法。不是把所有内容中文化，不是给所有App加聊天，也不是词典+OCR+模型开关合集。

### iPad候选：原文精读工作台
1. Files/系统分享打开合法可取得PDF，先PDF，不一开始吞所有格式；不要求先搬全库/注册才能读。
2. 保留原版式/页码；文本PDF优先原生提取，扫描页按页OCR，段序疑点可修正；不可选字也先出真实段落，不逼在源App选字。
3. 按需点段/选句译与解释，原文优先，也可主动开双语；宽屏并排、窄屏单列辅助，译文与模型解释视觉不同。
4. 公式图表保留原图/引用，不懂就说明；术语一致性可控，可看原词；关闭辅助不丢阅读位置。
5. 选择保存的片段连出处/译文可本地复看、导出。Zotero对接范围由代码成本定。

**内置阅读器门槛**：如果用户不愿导入或渲染/批注/目录/手写/导出明显退步，缩为“分享片段精读页”；若长时任务确需上下文/页锚，轻分享又不够。不能因安卓已有某技术就强造苹果差阅读器。

### iPhone候选：捕获—理解—回去 / 续读
文本/截图/文件主动分享→自己片段页按阅读序出译文→核对原图→结束回原App；合法文档可短时续读。同步后置，不让网络失败阻止本地原文。每页都截图分享负担大，只能算单页应急，不能称连续小说已解决。若不比系统省心也无出处复用价值，可以只当iPad/Android轻入口，甚至延后，不硬称同级旗舰。

### Android / Fold5候选：让两条路径竞争，不预定跨App最好
A跨App救援：权限就绪后明确入口→干净当前帧→自家面板至少一段真实译文（先不逼选原文）→点段优先/核对冻结原图→关闭回读；“本次截图”清楚，不贴旧定位到已滚动正文。新session授权算真实成本。
B文件精读：同iPad候选；Fold内屏按有效宽度并排、外屏单列，不做小字双栏。
用同一篇论文/PDF/小说对比A、B、Circle。A不抢手势、不反复折腾权限且胜系统才做主打；否则B主线、A有限救援。也可以先安卓验证，而不是两端全功能齐发。小说不可导出但能截图可A救援，保护黑屏即停止；不绕保护，不承诺全书，不接受反复呼出时要承认方案失败。

## 五、核心 / 后置 / 砍掉

**核心**
- 一个内容入口+一个完整读下去闭环；原文/译文/解释可区分可溯源。
- 不可选字能处理或明确失败；OCR/段序不靠模型猜。
- 原位保持、段落锚、取消恢复、本地已存内容、错误重试。
- 首段有效译文渐进完成，骨架/流光不算速度。
- 美感是硬要求：原文主角、安静排版，中英混排/公式留白/行长/字号/对比度/深色/折叠适配都纳入验收，不是最后换皮。
- 最小范围传云与明确同意；费用可理解、缓存复用、防重复扣费。

**后置**
- Zotero双向全库同步、跨设备全文库、全部电子书/Office格式、全书批量。
- 长聊天/自动总结、知识图谱、词卡复习/社交。先证实“继续原文”。
- 模型手动切换/BYOK/复杂prompt，不把配置负担当产品价值。
- 连续捕屏/自动翻页、实时覆盖/连续拖选，须专项触摸/权限/功耗验证。

**砍掉或不承诺**
- “所有App无感划词”“不拦触摸全屏隐形选区”“任何书都可读”“一次授权永久免提示”。
- 绕DRM/截图保护、伪装残障工具、重放手势到源App。
- 两端功能镜像；无来源万能聊天；AI解释伪装作者原文。
- 重建完整文献管理/万能稍后读；未经盲测称翻译胜DeepL；无验证称刚需/高留存/愿付费。

## 六、验证与成功定义：以下全是拟议门槛，不是假装现测

### 第一关：技术可行，不等于产品成功
- 固定合法24份案例：8数字PDF（双栏/脚注/公式），8扫描教材（倾斜/低清），8小说/网页屏幕（含不可选字、受保护负例）。保护负例不是破解目标。
- 设备：Fold5外/内屏、折叠旋转分屏；非三星Android；支持/不支持Apple Intelligence的iPhone；M系iPad。系统/地区/网络入记录。
- 拟议支持样本完成率≥95%；拒绝/黑屏/受限100%明确失败且不假显旧译；发布阻断集截图ID/页码/段落错配0、正常阅读误抢触摸0。
- 拟议权限已就绪、冷缓存、正常网络首段有效译文p50≤3秒/p95≤8秒；首次授权耗时并列且计入新用户真实总成本。做不到不宣传即时。
- 拟议收益前可见操作≤2次（首次授权单列）；返回原位≥95%。这是设计预算，不证明胜系统。
- 否定词、数值单位、公式引用、栏顺序误读按严重错误审查；参考由双语学生/助教制作，不用模型自评分代替。

### 第二关：真实任务收益，必须强基线
- 12–18名学生探索样本，论文/教材与小说分层，不代表总体统计。
- 平衡交叉顺序，真实材料对比原方式、Circle/Apple Reader或Live Text、匹配竞品（沉浸式PDF/Reader/SciSpace）和语渡。
- 20分钟读任务：理解题+原文证据定位、完成页/章节、中断次数、回找时间、授权/导入失败、负担与偏好。翻译次数/停留时长可能代表更卡，不当成功。
- 拟议理解不劣最佳现有方式，中断或任务时间至少一项改善≥25%；至少8/12无引导主动选语渡完成第二任务。小样本为去留信号，不称统计胜出。
- 观察是否真愿导入、是否要整页/几段、批注/Zotero是否刚需、小说能否接受逐页唤起，不用“你会用吗”替代行为。

### 第三关：两周自然使用与成本
- 明确同意后两周最小匿名事件，不默认采屏幕；区分没外文阅读机会与产品不用。
- 拟议12人中≥8人在有真实需求的≥3个独立日自发完成闭环，并能说出替代了什么，仅早期信号，不包装留存/PMF。
- 算每次有用闭环/20分钟阅读、缓存与失败重试成本，再做明确价格的付费选择/真实小试，不先拍脑袋无限套餐。
- 美感也验证20分钟眼疲劳、遮挡/错点、折叠字号、能否不看解释继续读；预览图不证明可用。

## 七、待四方裁决的问题
1. 最新代码哪条链路真能完成？哪些UI/stub，哪些有真机证据？本包不替代码审计下判断。
2. 首发只选一个楔子，是大学PDF精读、安卓救援还是别的？系统/沉浸式已足够时为什么还装？
3. iPad自建阅读器值工程成本吗？iPhone是旗舰还是轻入口？不能以已写代码证明值得。
4. 跨App落后Circle是否敢砍主打？苹果系统已够用是否敢延后？
5. 一周原型/两周阅读怎么证伪差异化？停止条件是什么？
6. 原文优先、低打断、可回原位等品味原则是否真作为发布门槛，愿为之砍什么？

结论属性：来源支持竞品声明与平台约束；产品定位/门槛为Grok侧待交叉审核假设。最终仍需最新代码和三方意见，不能冒称市场已验证。

## 增补：2026-11-23第二次API核验
Apple现行ScreenCaptureKit、SCStream、SCContentSharingPicker官方页已标iOS/iPadOS27+；官方Capturing screen content on iOS样例要求27+/Xcode27+，明确不再需要ReplayKit广播扩展。因此不能使用“没有广播target”否定27+路径，也不能承诺iOS16+可用。原文/URL与定向代码补读要求见grok-round1.md第0节。Accessibility Reader复核亦见其第1节，iOS26基础读/听与27AI翻译必须分开。
