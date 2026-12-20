# 语渡发布与维护

本轮先做 [DeepSeek 修复和双端功能同步](../roadmap/08-deepseek-and-platform-parity.md)，两端候选包同步验收。公开分发仍按 iOS 更新、Android 最终验收与分发的顺序推进。每次发版记录源代码提交、构建号、后端版本、验收结果和发布渠道。跨版本架构和历史截图见[语渡文档索引](../README.md)。

## 当前状态（2026 年 12 月 20 日补充 AI 与双端进展）

| 项目 | 已确认 | 下一项验收 |
| --- | --- | --- |
| iOS 已上架 | 国区公开版本为 **1.2.9**，App ID 为 `6760685092` | 沿用现有商品页及 `com.wang.yudu`，从实际可追溯的候选包提交更新。 [国区商品页](https://apps.apple.com/cn/app/%E8%AF%AD%E6%B8%A1/id6760685092) |
| App 备案 | 个人主体的 iOS App 备案已通过阿里云初审和工信部短信核验，12 月 14 日复核时处于 **管局审核** | [阿里云备案订单](https://beian.aliyun.com/pcContainer/myorder)页面预估 8 个工作日。收到通过通知后核对备案号和平台范围。 [阿里云管局审核](https://help.aliyun.com/zh/icp-filing/basic-icp-service/user-guide/administration-review) |
| 邮箱账号 | 北京 ECS 回环私测中，iPhone 模拟器已通过 App 发码、163 真实收件、填码登录。私测通道已撤 | 接入正式域名后按候选包做真机全流程、服务器重启和备份恢复验证。 [后台部署记录](../operations/backend_rollout_plan.md) |
| AI 翻译与详解 | 已测旧入口对 v2 任务返回 422。本机临时转换请求后，真实查词和翻译成功 | [AI1](../roadmap/08-deepseek-and-platform-parity.md#ai1-修复-deepseek-查词与翻译) 核对实际服务和构建参数，补齐新旧客户端兼容及双端真机验收。[代理与数据流](../architecture/system_architecture.md) |
| 双端功能同步 | 已安装的两端版本号相同，Android 包早于近期界面和复习改动 | [P4](../roadmap/08-deepseek-and-platform-parity.md#p4-同步-ios-和-android-功能) 同一提交生成两端候选包，逐项记录通过、失败和未测场景 |
| GitHub 开发基线 | 邮箱登录、原生安全存储、账号 API、SQLite 迁移和邮件适配已纳入 `v2`，账号专项 3 项 Flutter 测试和 5 项 Python 测试通过。 | 签名候选包生成后，将 Git 提交、构建号和验收结果一起登记。 [v2 开发索引](https://github.com/Wwang1119/lingfer/blob/v2/docs/README.md) |
| Android 公开分发 | 仓库已有内测与折叠屏验收记录 | iOS 候选稳定后安排 Android 正式签名、真机验收、备案平台变更与首个商店。 [Android 分发记录](android-distribution.md) |

## 发版顺序和验收

### 1. 现在可以推进的工作

- [ ] **[AI1 · 恢复联网查词](../roadmap/08-deepseek-and-platform-parity.md#ai1-修复-deepseek-查词与翻译)。** 两端用未缓存样本区分河岸与银行，检查流式翻译、解读、离线回退、重试与旧版兼容。
- [ ] **[P4 · 同步双端功能](../roadmap/08-deepseek-and-platform-parity.md#p4-同步-ios-和-android-功能)。** 核对安装包的提交、构建号和后端版本。附同一批材料的导入、阅读、查词、收藏、复习、跳回原文及升级结果，记录平台差异和待复测项。
- [ ] **核对 Apple 国区合规。** 在 App Store Connect 的现有 App 记录中查看「App 信息」和「App 合规」。按实际发布的翻译、详解等 AI 功能核对生成合成、安全评估、模型名称、算法或模型备案编号及第三方使用授权。Apple 要求既有国区 App 在 **2027 年 1 月 31 日前**完成声明验证；若语渡的功能属于应登记的生成式 AI 应用，另核对属地网信部门的应用登记要求。安排与 App 备案并行。 [Apple 中国大陆合规](https://developer.apple.com/help/app-store-connect/manage-compliance-information/view-china-mainland-compliance-information) · [国家网信办登记说明](https://www.cac.gov.cn/2026-11/20/c_1796918603542950.htm)
- [ ] **确定这版交付范围。** 以本地导入和阅读、翻译、生词复习、邮箱账号为核心。按正式包实际表现决定画中画、随屏阅读和扫描功能的介绍与截图。跨设备同步、多应用商店和迁移 AI 云服务安排在后续版本。
- [x] **将邮箱账号代码和测试提交到 `v2`。** 账号地址留空的构建隐藏登录入口。 [账号代码提交](https://github.com/Wwang1119/lingfer/commit/cef3598992331d5e33aab0ec9c71386b39268a0c)
- [ ] **登记签名候选包。** 固定 Git 提交、版本、构建号、后端版本和验收结果。实际地址仅保留在受控配置中。
- [ ] **完善 iOS 布局和可用性。** 已修复底部栏遮挡验证码抽屉，Flutter 测试通过。在真实 iPhone 窄屏、较大字号和 iPad 上查看浅色、米黄、深色主题，覆盖键盘、VoiceOver、验证码自动填充和粘贴。核对离线、超时、重发、过期、填错的反馈。
- [ ] **保护老用户数据。** 在真实 iPhone 上用 App Store 现有版准备测试书籍和学习记录，保留 App 原地升级到候选版。验证导入文件可打开，进度、书签、高亮和生词可读取，并实测导出及恢复支持的范围。覆盖升级打断后重开和后续重启。若路径或本地库结构变化，修复迁移后再发布。账号库保存邮箱标识及会话，书籍和学习数据目前在设备；在界面与隐私政策写明退出、删号和卸载各自的影响。
- [ ] **做 iOS 主流程回归。** 用自有或已获许可的素材测试宣称支持的文件类型、扫描或分享入口、没有文本层的 PDF、大文件与损坏文件。验证阅读进度、字号、字典、翻译、生词和收藏。用支持的最低系统和当前系统测试启动、后台恢复、断网和权限拒绝，按实际功能检查相机、相册、分享、画中画及所需权限提示。
- [ ] **核对 AI 服务配置和隐私。** 核实腾讯 SCF 实际部署版本和上游模型，按官方模型表配置，避免依赖旧别名。检查上传给 AI 的文本范围，向用户说明联网用途和第三方处理，按适用规则获取同意。服务端保管模型密钥，设置滥用拦截、用量告警和预算；现有客户端共享凭据按可被读取处理。 [Apple 审核指南](https://developer.apple.com/cn/app-store/review/guidelines/) · [DeepSeek 模型与计费](https://api-docs.deepseek.com/zh-cn/quick_start/pricing/)
- [ ] **制作 iOS 审核素材。** 准备实际版本截图、简明介绍、版本说明、支持入口、隐私政策 URL、商店隐私标签和审核说明。核对 App 语言、设备支持、权限说明、年龄评级以及必要的隐私清单和 SDK 声明。如果审核要登录，提前验证审查员可实际使用的测试方式，且本地阅读仍可由访客检查。 [Apple 创建新版本](https://developer.apple.com/help/app-store-connect/update-your-app/create-a-new-version)

- [ ] **准备 TestFlight 内测构建。** 在现有 App 记录创建新版本、上传构建并走团队内测。外部测试首个构建需 Beta 审核。国区正式发版等备案通过并经 Apple 核验，正式送审界面的具体要求以该 App 记录为准。 [Apple TestFlight](https://developer.apple.com/cn/help/app-store-connect/test-a-beta-version/testflight-overview/) · [Apple 上架状态](https://developer.apple.com/cn/help/app-store-connect/reference/app-information/app-and-submission-statuses/)

### 2. 备案完成与后台正式接入

- [x] 提交 iOS App 首次备案，完成阿里云初审、提交管局和工信部短信核验。
- [ ] 等待北京通信管理局审核结果。此阶段按订单、短信或邮件通知跟进。 [备案执行清单](../operations/backend_rollout_plan.md#备案与-app-store)
- [ ] **核对备案号和范围。** 查 App 名称、主体、iOS 平台和实际业务域名。按 Apple 和接入商要求把 App 备案号填入现有国区记录的「App 合规」，并在 App 的关于页展示及链接工信部查询。按实际服务核对公安联网备案要求。如 AI 代理的实际域名或服务架构改变，先问接入商是否需变更。 [App 合规入口变更](https://developer.apple.com/cn/help/app-store-connect/release-notes/) · [阿里云个人 App 备案](https://help.aliyun.com/zh/icp-filing/basic-icp-service/getting-started/quick-sta-rt-for-icp-filing-for-personal-app)
- [ ] **上线账号 HTTPS。** 按备案范围将 `api.lingfer.cn` 指向北京 ECS，配置有效 TLS、证书自动续期和反向代理。应用服务继续监听回环，管理端口限于授权入口。由代理覆盖来源头，并验证公网流量下 IP 限流仍正确。部署采用受限服务身份，为 DirectMail 保留实例角色的最小发信权限。将测试和生产的数据、密钥及配置隔离。
- [ ] **验收真实邮箱流程。** 用真机候选包验证申请验证码、真实收件、填码、重启 App 恢复登录、刷新会话、退出、登录过期和 App 内删号。使用测试账号检查单次消费、重复请求、限流、错码、过期、网络中断和邮件服务失败。覆盖常用邮箱，并核对发件域名 DNS 认证、投递失败和退信。分别检查进程存活与实际业务可用性。 [后端部署记录](../operations/backend_rollout_plan.md)
- [ ] **跑备份与恢复。** 切换前备份账号 SQLite，在隔离环境还原，校验库完整、会话失效及删号不因恢复旧快照而反向恢复。保留最近可用制品及兼容的迁移或回退操作。定期加密异地备份，并记录最近一次恢复日期。若邀请小范围私测者使用持久账号，先讲明测试数据的留存规则，使用正式账号库前安排可验证的数据迁移方案。

### 3. 更新 iOS 现有 App

- [ ] 从实际待发布提交生成签名构建。运行 Flutter 静态分析、现有测试和 Python 账号服务测试，确保正式构建指向正确的版本及后端。核对 App Store Connect 和 TestFlight 现有版本，按实际记录递增版本号、构建号，确认主 App、扩展、签名团队及共享能力。
- [ ] 通过 TestFlight 在旧版升级设备和新装设备验收，复测正式地址、访客阅读、邮箱登录、删号、隐私页面和 AI。逐项确认商店文案与提交版本一致。App 支持创建账号时提供 App 内删号。 [Apple 审核指南](https://developer.apple.com/cn/app-store/review/guidelines/)
- [ ] 在既有商品页创建更新版本。提交前复核 ICP 和 AI 材料，选择手动或分阶段发布。发布后用商店实际下载版本抽查启动、导入、AI、验证码和隐私政策。发现升级或登录故障时可暂停分阶段发布、回退兼容的服务器版本或提交客户端修复。保留出错版本及受影响场景的脱敏记录。 [Apple 分阶段发布](https://developer.apple.com/help/app-store-connect/update-your-app/release-a-version-update-in-phases)

### 4. Android 最后一轮验收与首店发布

- [ ] iOS 候选稳定后再做 Android 最终真机回归。至少覆盖普通手机和已有 Fold5 内测场景。按实际候选版验证文件导入与预览、横竖屏和折叠切换、键盘、会话恢复、同包原地升级、通知、分享和权限拒绝。若发布随屏阅读，验证系统授权、前台通知、切回、锁屏和资源释放。
- [ ] 用 `com.wang.lingfer` 的实际发布签名生成候选包，核对 `versionCode`、目标 SDK、架构、权限、发布签名指纹及包格式。验收商店实际安装包及后续同签名更新，离线加密备份签名材料及恢复说明。
- [ ] 核对当前 iOS 备案的范围，稳定签名后通过同一 App 的备案变更补 Android 运行平台。以服务商要求填写实际包名、签名及域名信息。待平台信息符合商店要求后提交。 [阿里云多平台备案](https://help.aliyun.com/zh/icp-filing/basic-icp-service/support/basics-about-icp-filling-for-apps) · [阿里云变更备案](https://help.aliyun.com/zh/icp-filing/basic-icp-service/change-the-record)
- [ ] 首次只维护一个国内 Android 渠道。准备个人主体材料、备案、签名包、版权证明、隐私政策、数据与权限说明、商店图文和审核说明。先看个人账号后台实际开放的发布入口及 AI 功能资格，再决定首店和是否办理软著。

| 渠道 | 本项目的处理方式 |
| --- | --- |
| vivo 应用商店 | 首店候选之一。已公告开放个人开发者上架通道，实际 APK、版权和 AI 材料按账号后台预审。 [官方公告](https://www.vivo.com.cn/brand/news/detail?id=1389&type=1) |
| 华为应用市场 | 另一首店候选。先看 Android APK 的提交入口和个人承诺函要求，按实际功能查 AI 所需资质和标识；原生鸿蒙的发布另走对应构建和流程。 [APK 上架](https://developer.huawei.com/consumer/cn/doc/app/agc-help-releaseapkrpk-0000001106463276/) · [资质要求](https://developer.huawei.com/consumer/cn/doc/app/80301/) |
| 腾讯应用宝 | 第二阶段候选，先核对当前个人账号入驻、版权证明和审核类别。 [腾讯应用开放平台](https://app.open.qq.com/) |
| 小米应用商店 | 现行官方标准暂停新个人开发者账号申请，新应用还有软著等要求。观察账号和规则更新后排期。 [账号标准](https://dev.mi.com/distribute/doc/details?pId=1731) · [资质问答](https://dev.mi.com/xiaomihyperos/documentation/detail?pId=2251) |
| OPPO 软件商店 | 后续候选，核实账号可用权限和电子软著要求后再排期。 [APK 上架要求](https://open.oppomobile.com/new/developmentDoc/info?id=10035) |

## 上线后维护

| 频率 | 检查与保留的资料 |
| --- | --- |
| 日常自动 | 账号进程可用性、HTTPS 到期、磁盘和备份是否成功。监看异常登录和发信量、AI 错误率与消耗；告警保留脱敏信息。账号数据库每天加密备份到独立位置，备份保留周期与删号规则一致。 |
| 每周 | 看商店崩溃和用户反馈、邮件退信与验证码成功率、翻译延时及 AI 异常；复核北京 ECS、CDT、DirectMail、腾讯 SCF 和上游模型账单。服务器续费、流量、函数执行和模型调用各自计费。 [后台资源记录](../operations/backend_rollout_plan.md) · [DirectMail 计费](https://help.aliyun.com/zh/direct-mail/billing-methods) · [腾讯 SCF 计费](https://cloud.tencent.com/document/product/583/17299) |
| 每月 | 用测试账号和真机走发布后的收件与登录；做一次异地恢复抽查，检查系统和依赖更新。耗时的功能升级可单独排期，用小版本修复高影响缺陷。 |
| 每次发版 | 维护 Git 提交、版本号、签名制品、依赖和迁移记录；更新截图、权限、隐私披露、审核说明、验收结果及回退入口。 |
| 续费和平台变更 | 提前核对域名、ECS、Apple 开发者会员、签名和 TLS 证书、Android 签名备份以及政策截止日期。私有运维记录保留续费入口、负责人和恢复步骤，公库记录产品版本和公开资料。 |
| 故障时 | 先分别确认登录、邮件、AI 和本地阅读的影响。保留所需的脱敏日志，隔离故障依赖，按已演练流程切换或恢复，复测老版本和当前版本，再记录根因与修复。 |

## 仓库导航和公开项目资料

- [项目首页](../../README.md)介绍产品、公开版与分支状态。项目介绍和公开截图优先采用当前可安装版本。
- [文档索引](../README.md)按发布、架构、开发和历史验收组织。`docs/release/` 维护当前发版清单和后续上线记录；早期方案、验收报告和截图见[历史资料](../archive/README.md)。
- [v2 分支](https://github.com/Wwang1119/lingfer/tree/v2)的 `lib/` 是 Flutter 代码，`ios/` 和 `android/` 是平台工程，`assets/` 放内置素材及来源，`server/` 放服务器代码，`test/` 和 `tool/` 放测试及开发工具。账号代码完成审查后进入相应目录。
- [公开文档](../README.md)保留架构图、安装或开发方式、隐私与支持入口。发布前选几张版本对应的截图，准备简短变更记录，注明词表、书籍和其他素材的授权来源。个人证件、生产密钥、签名文件和用户日志只存于受控位置。
