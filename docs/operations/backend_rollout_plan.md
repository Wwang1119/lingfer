# 语渡后端部署与邮箱验证码计划

更新于 2026-12-14。语渡以北京个人主体提交首次 App 备案，阿里云初审与工信部短信核验已完成，[阿里云备案订单](https://beian.aliyun.com/pcContainer/myorder)显示「管局审核」，页面预估 8 个工作日。实际完成时间以管局通知为准。北京 ECS 的私测账号服务已完成真实验证码登录。正式账号 API 拟使用 `api.lingfer.cn`，由语渡后台生成验证码，通过阿里云 DirectMail 投递。

旧版、v2 和计划中的账号后台的数据流见 [架构图](../architecture/system_architecture.md)。相关文档和历史验收见 [文档索引](../README.md)。

## 已确认的资源

| 项目 | 状态 | 下一次核对 |
| --- | --- | --- |
| 阿里云北京 ECS | 学生券抵扣后首年实付 ¥0。控制台再次确认该实例符合备案条件，免费名额已用 0/5 | 在 App 接入信息步骤选择该实例，上线前复核到期日和续费价 |
| 公网流量 | 已为 ECS 启用 CDT。符合条件的中国内地 BGP 公网出流量按账号共用 20 GB/月免费额度，超出按量计费 | 上线后查看 CDT 用量和账单。参见 [CDT 公网计费](https://help.aliyun.com/zh/cdt/internet-data-transfers/) |
| `lingfer.cn` | 2026-12-08 购买一年，实付 ¥30，2027-12-08 到期。域名实名已通过，后缀和注册服务商也已通过阿里云初步检查 | 在备案表中核对域名持有者与个人备案主体一致，续费以 [阿里云域名控制台](https://dc.console.aliyun.com/) 为准 |
| iOS 商店 | [语渡 Lingfer 的中国大陆商品页](https://apps.apple.com/cn/app/%E8%AF%AD%E6%B8%A1/id6760685092) 已核实，沿用现有 App 记录 | 到「App 合规」核对备案和提审材料 |
| 旧 App 备案 | App Store Connect → 语渡 →「App 合规」的中国大陆 ICP 备案号字段为空。工信部按「语渡」精确查询共 1 条，属于另一备案主体，尚无证据匹配当前 App。腾讯云此前查看的账号没有显示备案记录或订单 | 以工信部对应 App 的记录或接入商核实为准 |
| 腾讯云 AI 代理 | 北京地域的 `yudu-proxy` 云函数在列且状态正常。12 月 1–7 日该账号的「云函数 SCF」费用为 ¥0.00 | 复核正式安装包的代理地址和实际调用，后续账单以出账为准 |
| 账号与发信 | DirectMail 发件域名 `mail.lingfer.cn` 已验证。语渡在北京 ECS 私测通过 App 发码、163 真实收件、验码和登录会话 | 真机复测、生产 HTTPS 和上线验收待完成 |

## 备案与 App Store

- [x] 域名实名已通过。2026-12-08 收到阿里云短信，提示使用域名备案前至少等待三天完成信息同步。
- [x] 域名实名短信提示的三天等待期已满。阿里云域名工具确认后缀及注册服务商符合条件，域名持有者一致性以申请中的校验为准。
- [x] 2026-12-12，确认北京 ECS 可备案。阿里云已通过语渡 App 的个人主体基础校验，判定为首次备案。
- [x] 2026-12-14，原未提交的备案草稿已放弃，同一 App 按北京个人主体重做基础校验并通过。
- [x] 已完成主办者手机号核验。App 图标、分类、iOS 特征及后台域名已录入，已选择北京 ECS 实例和账号域名 `api.lingfer.cn`。
- [x] 2026-12-14，提交前已核对证件及人脸核验材料，首次 App 备案已提交阿里云初审。 [个人 App 备案指南](https://help.aliyun.com/zh/icp-filing/basic-icp-service/getting-started/quick-sta-rt-for-icp-filing-for-personal-app)
- [x] 阿里云初审通过，订单已提交管局。
- [x] 工信部短信核验完成，阿里云控制台显示该步骤已勾选。
- [ ] 等待北京通信管理局审核。页面预估 8 个工作日，以实际短信、邮件或订单状态为准。 [管局审核说明](https://help.aliyun.com/zh/icp-filing/basic-icp-service/user-guide/administration-review)
- [ ] 通过后核对 App 名称、备案号、运行平台和域名，更新 App 关于页与 App Store Connect，按发版清单完成正式账号 API 接入。 [发布清单](../release/README.md)

1. 在 [工信部 APP 备案查询](https://beian.miit.gov.cn/#/Integrated/recordQuery) 选「APP」，按安装显示名「语渡」精确查。必要时再按「语渡 Lingfer」、已知历史名称或备案号查询。不同主体可以使用相同 App 名称。按主体及可见的包名核对结果，必要时通过拟用接入商核对主体旧记录。 [App 同名备案问答](https://cloud.tencent.cn/document/product/243/97691)
2. 若查到语渡有效 App 备案，沿用该记录。已由其他服务商接入、准备迁入阿里云时，按阿里云流程办理新增接入，并通过 App 变更将新域名纳入备案。普通接入单本身不支持添加新域名，具体办理顺序由接入商核定。若只有已备案主体，新增 App；主体也没有记录则走首次备案。 [备案类型](https://help.aliyun.com/zh/icp-filing/basic-icp-service/product-overview/the-icp-record-type) · [接入备案问答](https://help.aliyun.com/zh/icp-filing/basic-icp-service/support/access-for-the-record-the-faq/) · [App 域名变更](https://help.aliyun.com/zh/icp-filing/basic-icp-service/support/for-the-record-domain-faq)
3. 在 [阿里云备案系统](https://beian.aliyun.com/) 填写 App 接入信息时，选择已核验的北京 ECS，按实际部署和 App 构建配置填报后台域名。账号 API 计划使用 `api.lingfer.cn`。 [域名核验](https://help.aliyun.com/zh/icp-filing/basic-icp-service/user-guide/prepare-and-check-the-domain-name) · [App 后台域名填写](https://help.aliyun.com/zh/icp-filing/basic-icp-service/user-guide/fill-in-app-information)
4. 发布新版前确认 Apple「App 合规」里的人工智能生成或合成内容声明及安全评估是否适用于语渡的实际功能。控制台提醒适用的现有 App 在 2027-01-31 前补齐所需材料。正式提供账号注册时，一并准备 App 内发起账号删除的入口、隐私政策和审核说明。 [Apple 合规说明](https://developer.apple.com/cn/help/app-store-connect/reference/app-information/app-and-compliance-information) · [App 内账号删除](https://developer.apple.com/help/app-review/guideline-reference/5-1-1-account-deletion)

## 仓库中的后端现状

| 分支与位置 | 已提交的实现 |
| --- | --- |
| 默认分支 `main` · [`cloudbase/deepseek_proxy/`](https://github.com/Wwang1119/lingfer/tree/main/cloudbase/deepseek_proxy) | 腾讯云的 DeepSeek 转发云函数，另有本地开发用 HTTP 适配器。目录沿用 CloudBase 名称，实际资源在腾讯云 SCF 控制台。学习数据可以本地备份和恢复。 |
| 开发分支 `v2` · [`server/proxy/`](https://github.com/Wwang1119/lingfer/tree/v2/server/proxy) | 任务式 AI 代理，包含上下文翻译和段落解读的流式响应，支持进程内限流。Flutter 使用本地 SQLite。 |
| 北京 ECS 与账号系统 | 私测账号 API 已部署于北京 ECS，使用 SQLite 与 DirectMail。iPhone 模拟器完成真码登录。公开接口、正式包接入和跨设备学习数据同步仍待落实。 |

两条分支的 `lib/` 是 Flutter 客户端，`ios/` 和 `android/` 是原生工程，`assets/` 是资源，`test/` 是测试。`main` 的 `docs/` 包含发布说明、历史计划和 UI 验收截图，当前后台与备案状态以本文为入口。实现工作以 `v2` 为基础。

## 第一阶段 · 开发账号服务并对接真实发信

备案等待期间可开发 Flutter 登录页、配置邮件 DNS、在 ECS 私测环境联调真实验证码。正式账号 API 等备案通过后再对外开放。 [可直接交给实现 AI 的完整提示词](../archive/auth_implementation_prompt.md)

- 以当前 `v2` 开发代码为基础。Flutter 从设置页进入邮箱登录，在独立的账号模块读取 `AUTH_BASE_URL`。现有 AI 代理在构建时配置地址，账号服务先独立验证。 [v2 设置页](https://github.com/Wwang1119/lingfer/blob/v2/lib/features/settings/ui/settings_screen.dart) · [v2 AI 客户端](https://github.com/Wwang1119/lingfer/blob/v2/lib/core/ai/ai_client.dart)
- 提供请求验证码、校验并登录、查询当前用户、刷新会话、退出，以及 App 内发起删除账号的接口。把邮件发送封装成独立适配器，接入已开通的 DirectMail。单机私测可以使用单实例数据库，交付可重复执行的数据迁移和测试。
- 由服务器用安全随机数生成 6 位码，数据库存带服务端密钥的验证码摘要。初始测试参数为 10 分钟有效、60 秒重发间隔、每个挑战最多 5 次校验。限制邮箱、来源 IP 和全局发码量，发码响应避免泄露邮箱是否已注册。校验成功后原子消费挑战并建立会话。用系统安全存储保存会话凭据，服务端按当前用户校验数据归属。
- 本地验收涵盖首次登录、再次登录、错误码、过期、重放、并发校验只有一次成功、发码和验码限流、发送失败、刷新和退出撤销、账号隔离与账号删除。日志记录请求标识和错误类别，邮箱用脱敏值。

## 第二阶段 · 北京 ECS 私测和真实发信

2026-12-09 已通过 iPhone 模拟器经临时通道发码、真实收件和登录。数据库保留在 ECS，账号接口仅监听本机，验收用临时通道已撤销。真机、服务重启及备份恢复验收仍待完成。

1. 使用独立服务账户运行开发环境，应用与数据库先监听本机或私网。SSH 使用密钥并限制管理来源。通过 SSH 隧道访问测试 API，核对服务重启、健康检查、日志和数据库备份恢复。开发与生产各用独立的数据库、配置和会话密钥。
2. 复用已开通的 [阿里云邮件推送 DirectMail](https://www.aliyun.com/product/directmail) 杭州区域和实际账户额度，北京 ECS 通过杭州公网 HTTPS 接入点 `dm.aliyuncs.com` 调用 `SingleSendMail`。由语渡后端生成、校验验证码并处理重发，DirectMail 负责邮件投递。 [开通流程](https://help.aliyun.com/zh/direct-mail/purchase-procedure) · [地域接入点](https://help.aliyun.com/zh/direct-mail/api-endpoints/) · [单封发信 API](https://help.aliyun.com/zh/direct-mail/api-dm-2015-11-23-singlesendmail/)
3. 复用已通过 SPF、DKIM、DMARC、MX 校验的 `mail.lingfer.cn` 与触发型发件人 `verify@mail.lingfer.cn`。ECS 使用最小权限实例 RAM 角色和短期凭据。发信请求、凭据和验证码都在服务端处理。 [发信域名配置](https://help.aliyun.com/zh/direct-mail/user-guide/how-to-configure-sending-domain-names) · [ECS 实例 RAM 角色](https://help.aliyun.com/zh/ecs/user-guide/attach-an-instance-ram-role-to-an-ecs-instance)
4. 开启真实发信时，将测试收件人限为指定列表，并配置全局测试发信上限。用获授权的 QQ 和 163 收件箱实测。在 Flutter 申请验证码、收到邮件后把码填回 App 完成登录，再测试重发。记录收到时间、收件箱或垃圾箱和失败原因。邮件 API 返回成功只表示发信请求已受理，真实到达以邮箱和投递记录为准。
5. 费用按邮件量核算。官方公开额度为每主账号**总计 2,000 封**，每天最多免费 200 封。超出免费额度后的按量单价为 ¥2/千封，以开通时计费页为准。 [邮件推送计费](https://help.aliyun.com/zh/direct-mail/billing-methods)

## 第三阶段 · 正式上线验收

- [ ] 域名实名、适用的备案和 Apple 合规材料已核实。备案通过后，将 `api.lingfer.cn` 解析至 ECS，部署 HTTPS 并验证续期方式。
- [ ] 正式 API 从 iOS 真机测试通过。HTTPS 仅暴露应用入口，数据库和管理入口保持在私网或受限管理端。用户数据和收费相关操作均由服务端验证会话和数据归属。
- [ ] 验证码真实投递、限流、会话撤销、账号删除、隐私告知、实例重启、备份恢复以及回滚均有验收结果。正式构建使用生产地址，并检查测试账号及调试入口的隔离。
- [ ] 若后续迁移现有 AI 代理，另做兼容验收。仓库当前代理采用腾讯云事件函数入口，移到 ECS 需要 HTTP 接入层并验证普通 JSON、流式响应和旧版客户端。先核实现用凭据和旧客户端依赖，按影响范围安排凭据轮换和版本切换。 [v2 代理实现](https://github.com/Wwang1119/lingfer/blob/v2/server/proxy/index.js)
- [ ] GitHub 提交中仅放代码、示例配置和脱敏的验收结果。真实凭据、验证码、会话、数据库、服务器公网 IP、订单与身份证明保存在各自的受限位置。

## 给实现 AI 的首个任务

从 `v2` 当前代码实现邮箱登录的第一段可验收功能。交付 Flutter 登录入口、北京 ECS 私测账号 API 和已授权测试邮箱的真实验码登录记录。 [实现提示词与验收清单](../archive/auth_implementation_prompt.md)
