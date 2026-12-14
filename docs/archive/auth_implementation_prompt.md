# 给实现 AI 的任务 · 语渡邮箱登录和账号后台

请从 [语渡 GitHub 的 v2 分支](https://github.com/Wwang1119/lingfer/tree/v2) 开始，交付 Flutter 邮箱登录页面、账号 API 和北京 ECS 上的真实发信私测。本任务以**真实邮箱收到验证码、在 App 输入该邮件里的码并成功登录**为验收。进度背景见 [后端部署计划](../operations/backend_rollout_plan.md)。

## 备案等待期间的实施范围

- 现在可以开发 Flutter 和服务端，在北京 ECS 的回环或私网运行账号 API，配置发信子域、测试真实邮件，并验证账号数据与会话。等备案通过后再将正式 `api.lingfer.cn` 的 HTTPS 接口向公众开放。 [阿里云关于 DNS 和备案的说明](https://help.aliyun.com/zh/dns/pubz-filing-domain-name-related-faq)
- 用独立的 `AUTH_BASE_URL` 接入账号 API。现有设备内书架、阅读进度、生词、批注和腾讯云 SCF 的 AI 代理各走原来的链路。跨设备同步和 AI 迁移作为后续独立任务。
- 基于已购北京 ECS 和阿里云 DirectMail 实施。发信配置使用杭州公网 HTTPS 接入点 `dm.aliyuncs.com`，调用 `SingleSendMail`。实际发信地址见部署计划当前状态，目标是 `verify@mail.lingfer.cn`。 [API 地域接入点](https://help.aliyun.com/zh/direct-mail/api-endpoints/) · [SingleSendMail](https://help.aliyun.com/zh/direct-mail/api-dm-2015-11-23-singlesendmail/)

## Flutter 登录流程

1. 在设置页增加「邮箱登录」入口。支持输入邮箱、请求 6 位验证码、重发倒计时、输入验证码、错误和过期提示。首次验证通过创建账号，再次验证同一邮箱登录原账号。
2. 登录后显示脱敏邮箱和账号状态，并提供退出和发起删除账号。用系统安全存储保存会话，在重启后恢复有效登录。退出或删除时清空本地会话，保留本地阅读功能。关闭账号功能时要明确区分云端账号数据与设备上的书籍数据。
3. 使用独立的私测地址配置。尽可能完成 iOS 真机验收，报告中准确注明实际用的是哪种设备和网络路径。 [Apple App 内删除账号要求](https://developer.apple.com/help/app-review/guideline-reference/5-1-1-account-deletion)

## 账号后台与发信

1. 在 ECS 部署独立账号服务和私有数据库，先满足单机可持久化、可迁移和可备份。下面是建议接口。
   - `POST /v1/auth/email/challenges` 发码
   - `POST /v1/auth/email/verify` 验码并建立会话
   - `GET /v1/me` 查询账号
   - `POST /v1/auth/refresh` 刷新会话
   - `POST /v1/auth/logout` 撤销会话
   - `DELETE /v1/me` 发起删除账号
2. 服务端用安全随机数生成验证码，仅持久化带独立密钥的摘要、过期时间和尝试次数。先以有效期 10 分钟、重发间隔 60 秒、最多 5 次校验作为可调初始值。按邮箱、来源 IP 和全局做持久化限流。校验和一次性消费使用原子操作。会话凭据由服务端签发、验证并可撤销。
3. 服务端接入真实 DirectMail。使用 ECS 实例 RAM 角色及 SDK 短期凭据，权限限制为发送所需操作。生产凭据、验证码、会话原值和原始邮箱地址留在受限运行环境。日志只记录脱敏邮箱、请求标识、耗时和错误类型。 [ECS 实例 RAM 角色](https://help.aliyun.com/zh/ecs/user-guide/attach-an-instance-ram-role-to-an-ecs-instance)
4. 保持私测服务绑定回环或私网，使用 SSH 隧道或受限私网访问。iOS 私测需要 HTTPS 时，用证书匹配的测试域名和私有解析，必要时通过 DNS‑01 验证签发证书。保留 ATS 和证书校验，使用独立开发配置。 [DNS‑01 说明](https://letsencrypt.org/docs/challenge-types/)

## 可验收交付

- 从 Flutter 设置页输入获授权的测试收件地址，实际收到来自语渡发信地址的邮件，输入邮件里的真实码，在 App 登录成功。
- 给已获授权的 QQ、163 收件箱分别实测。若目前只有一个获授权邮箱，先通过该邮箱完成真实闭环，并记录待补的邮箱测试。阿里云返回请求成功是发信受理，收件与登录分别验收。
- 跑通重启后恢复登录、退出撤销及账号删除。校验错误码、过期、重发旧码、重放、并发、发送失败、限流和账号隔离。说明测试环境、实际操作、通过项、阻塞项及回滚步骤。
- 交付 Flutter 代码、账号服务、数据库迁移、环境变量示例和私测部署步骤。报告可记录脱敏的 DirectMail 请求标识与到达时间。实际未收件或未从 App 验码的阶段标记为待验收。
