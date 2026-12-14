# 语渡的客户端与后端架构

更新于 2026-12-09。本文对应 `main` 的旧版实现、`v2` 的重构实现，以及准备在北京 ECS 上建设的账号后台。阿里云备案、部署顺序与测试清单见 [后端部署计划](../operations/backend_rollout_plan.md)。

## 先分清各部分的职责

| 部分 | 做什么 | 当前在哪里 |
| --- | --- | --- |
| Flutter 客户端 | 显示书架与阅读页面、导入文档、管理词汇和复习、处理用户操作 | iPhone 或 Android 设备 |
| 本地文件和数据库 | 保存文档、阅读进度、学习数据与 AI 缓存 | 用户设备。旧版主要使用本地文件和偏好存储，`v2` 使用本地文件和 Drift SQLite |
| AI 代理 | 接收 Flutter 的请求、校验和限制请求，用服务器的凭据调用模型 | 腾讯云北京云函数 SCF。旧仓库目录沿用 `cloudbase` 命名 |
| DeepSeek | 生成翻译、词义、解释或 OCR 清理结果 | 模型服务商的 API |
| 账号 API | 发起邮箱登录、校验验证码和登录会话，后续按账号管理同步数据 | 计划部署至北京 ECS，拟用 `api.lingfer.cn` |
| DirectMail | 将语渡服务端生成的验证码邮件投递到 QQ、163 等收件箱 | 已开通阿里云邮件推送，账号 API 接入待实现 |

2026-12-08 核对腾讯云控制台，北京地域的 `yudu-proxy` 云函数状态为「正常」，12 月账单列出的产品是「云函数 SCF」，截至 12 月 7 日显示 ¥0.00。当前登录的 CloudBase 页面未显示语渡环境。生产 App 每个版本实际配置的地址和线上调用仍需核对对应构建及监控。 [SCF 产品说明](https://cloud.tencent.com/product/scf) · [腾讯云账单口径](https://cloud.tencent.com/document/product/555/96169)

## 旧版 main · 手机保存学习数据，云函数转发模型请求

```mermaid
flowchart LR
    A["Flutter 语渡"]
    L["设备内<br/>文档、学习数据、译文缓存"]
    C["腾讯云云函数 SCF<br/>校验共享凭据和请求"]
    D["DeepSeek<br/>生成结果"]
    A <-->|读写| L
    A -->|同意后发送文本和 messages| C
    C -->|用服务端模型凭据调用| D
    D -->|模型 JSON| C
    C -->|返回结果| A
```

1. **正常阅读与学习**经过手机里的 Flutter 页面。导入原文、扫描内容和译文缓存使用应用目录文件。词汇、学习状态和阅读快照等使用 `SharedPreferences`。手动 JSON 学习备份覆盖已存词、已知词及关联复习状态。 [本地状态与备份](https://github.com/Wwang1119/lingfer/blob/main/lib/features/companion/companion_controller.dart#L683) · [导入文件](https://github.com/Wwang1119/lingfer/blob/main/lib/services/imported_file_store.dart#L18)
2. **点 AI 查词或翻译**时，客户端先检查 AI 使用同意，整理需要的文本及提示词，生成 `messages[]`，再向构建时配置的代理地址发送请求。 [Flutter AI 服务](https://github.com/Wwang1119/lingfer/blob/main/lib/services/ai_translation_service.dart#L99)
3. **AI 代理函数**校验共享请求凭据和输入长度，使用服务端的 DeepSeek 凭据转发请求，再返回上游 JSON 或错误。仓库还有一个把该处理器接到本地 HTTP 服务的开发脚本。此流程里，模型由 DeepSeek 执行，函数负责转接。 [旧版代理](https://github.com/Wwang1119/lingfer/blob/main/cloudbase/deepseek_proxy/index.js#L78) · [本地 HTTP 适配器](https://github.com/Wwang1119/lingfer/blob/main/cloudbase/deepseek_proxy/dev-server.js#L8)

## 重构版 v2 · 任务式代理与本地数据库

```mermaid
flowchart LR
    V["Flutter 页面<br/>书架、阅读、词汇、设置"]
    F["设备内原文件与 OCR"]
    S["Drift SQLite<br/>段落、进度、生词、批注、复习、缓存"]
    A["AiClient"]
    C["v2 仓库的云函数处理器<br/>按任务选提示词、校验、限流"]
    D["DeepSeek"]
    V --> F
    F -->|提取文字写入| S
    V <-->|阅读和学习状态| S
    V -->|需要 AI 时| A
    A <-->|查缓存与写入结果| S
    A -->|本地无结果时发送任务及必要文本| C
    C <-->|模型请求与回答| D
    C -->|JSON 或 SSE 增量| A
    A -->|渲染解释和翻译| V
```

- **客户端分层。** Flutter 页面交给路由管理。Riverpod 用来组织服务和页面状态。导入模块管理本地文件、提取原文。阅读和词汇模块读写 Drift SQLite。数据库包括书籍与进度、章节和段落、已知词、保存的单词与语境义、SM‑2 复习、本地高亮和 AI 缓存。扫描先在设备上识别文字，可选的 AI 清理步骤发送识别出来的文本。 [客户端入口](https://github.com/Wwang1119/lingfer/blob/v2/lib/main.dart#L11) · [路由](https://github.com/Wwang1119/lingfer/blob/v2/lib/app/router.dart#L39) · [SQLite 表](https://github.com/Wwang1119/lingfer/blob/v2/lib/core/db/tables.dart#L43)
- **AI 任务接口。** 客户端会查本地缓存。需要发请求时，发送任务名、提示词版本及输入。代理按任务选择内置提示词，校验输入并调用 DeepSeek。六类任务是单词语境义、段落批量词义、普通翻译、OCR 清理、语境翻译和段落解读。语境任务可携带正文选段和必要的上下文。 [客户端](https://github.com/Wwang1119/lingfer/blob/v2/lib/core/ai/ai_client.dart#L164) · [任务定义](https://github.com/Wwang1119/lingfer/blob/v2/server/proxy/index.js#L19)
- **两种返回方式。** 普通任务拿到完整 JSON，代理按任务校验结构。语境翻译和段落解读可走 SSE，得到多条增量消息，客户端逐步渲染，再缓存可解码的最终结果。缓存键包含任务、提示词版本和输入，语境任务还使用书籍、选段和上下文信息。生产能否即时收到增量取决于云函数 HTTP 入口及部署方式，需在线验收。 [代理流式返回](https://github.com/Wwang1119/lingfer/blob/v2/server/proxy/index.js#L464) · [客户端 SSE 与缓存](https://github.com/Wwang1119/lingfer/blob/v2/lib/core/ai/ai_client.dart#L234)
- **限流和用户身份。** 当前默认限制按安装标识、IP 和全局请求次数计数，放在函数进程内存里。多实例各自计数，冷启动会重新开始。安装标识标记一份 App 安装，登录会话用于证明具体用户是谁。后续用户权限和跨实例用量要由账号后台实现。 [计数存储](https://github.com/Wwang1119/lingfer/blob/v2/server/proxy/index.js#L63) · [调用前限流](https://github.com/Wwang1119/lingfer/blob/v2/server/proxy/index.js#L422)

## 计划中的账号后台 · 北京 ECS 管账号，DirectMail 送邮件

以下是目标设计。邮箱登录和跨设备同步仍是实施计划。DirectMail 已按量开通，发信子域已通过验证，已创建触发型发件人 `verify@mail.lingfer.cn`。已向一个获授权的 163 测试邮箱发送真实测试邮件。阿里云发信接口返回 HTTP 200，投递详情显示 SendOk，163 收信服务器返回 250。

```mermaid
flowchart LR
    A["Flutter v2"]
    L["手机内 SQLite 与原文件"]
    subgraph ECS["北京 ECS · 计划"]
        G["api.lingfer.cn<br/>HTTPS 账号 API"]
        S["私有数据库<br/>用户、验证码摘要、会话"]
        B["同步接口<br/>后续阶段"]
        G <--> S
        G -->|以后按用户授权| B
    end
    M["阿里云 DirectMail"]
    E["用户的 QQ、163 等邮箱"]
    C["现有腾讯云 SCF AI 代理"]
    D["DeepSeek"]
    A <-->|本地阅读| L
    A -->|申请验证码、验证、刷新或退出| G
    G -->|服务端发信请求| M
    M -->|投递验证码| E
    E -.->|用户抄码回 App| A
    A -->|现阶段 AI 路径| C
    C --> D
```

**一次邮箱登录的流程**

1. 用户在 App 输入邮箱，Flutter 向账号 API 申请验证码。ECS 根据邮箱和来源检查频率，用安全随机数生成短期有效的 6 位码。数据库保存校验用的摘要、到期时间和尝试次数。
2. ECS 调用 DirectMail 发一封邮件，用户从自己的邮箱取出码并输入 App。发件服务接收送信请求，登录判断留在语渡后台。
3. App 将码提交至账号 API。服务器校验验证码并作一次性消费，建立该用户的会话。以后访问账号资源时由服务端依据会话识别用户，并验证数据归属。退出和账号删除会撤销对应权限。

### 施工和切换顺序

1. **本地开发。** 加独立账号模块，对接真实 DirectMail，从请求验证码跑到登录、会话刷新、退出与删除账号。测试错码、过期、重放、并发、频控和不同账号的数据隔离。
2. **ECS 私测。** 账号服务和数据库先通过本机或私网连接。用 SSH 隧道验证。使用已验证的发信子域，通过真实 DirectMail 在获授权的 QQ、163 邮箱测试收件与退信，并在 App 输入验证码完成登录。
3. **正式上线。** App 备案通过后为 `api.lingfer.cn` 配 DNS 和 HTTPS。客户端以独立账号 API 地址接入，手机上的文档和学习数据沿用设备内存储。之后再规划生词、阅读进度与批注等跨设备数据，确定字段、冲突规则和本地数据迁移策略。
4. **如需锁住 AI 的调用额度。** 登录先保护账号服务。要让 AI 请求也按账号授权，需要让 AI 网关验证用户会话并按用户记用量。可以把已验证的账号网关放在现有 AI 代理前，也可以评估将代理迁到 ECS。迁移需要额外的 HTTP 接入层、真机 SSE 测试和旧版客户端切换方案。

[部署与备案执行清单](../operations/backend_rollout_plan.md) · [v2 工程分层文档](https://github.com/Wwang1119/lingfer/blob/v2/docs/ARCHITECTURE.md)
