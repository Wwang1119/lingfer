# 语渡 v2 阅读代理

在当前目录执行 `node http.js`。运行文件为 `index.js`、`http.js` 与 `prompts/*.v1.txt`。使用 Node.js 18 及以上版本的内置模块，建议部署使用仍在维护期的 Node.js 版本。本机测试版本为 24.24.0。

## 接入

服务只监听 `127.0.0.1:18771`。通过同机 Nginx 终止 HTTPS，向后端转发 `POST /v1/ai`，将 `X-Real-IP` 覆写为 `$remote_addr`，关闭响应缓冲，读取超时建议至少 60 秒，限制请求体为 64 KiB。若另有 CDN 或负载均衡，需先校准可信来源与真实客户端 IP。避免记录请求头、请求体、响应正文和 URL 查询参数，关闭 HTTP 调试日志。

`GET /healthz` 用于本机探活。返回 `{"ok":true,"modelReady":true}` 仅表示配置通过本地检查。实际模型权限、额度、网络、HTTPS 和流式传输仍需在部署后分别验证。

客户端的 `DEEPSEEK_PROXY_URL` 应为完整 HTTPS 地址，包含路径 `/v1/ai`。需要 `Content-Type: application/json`、`X-App-Secret` 与 `X-Install-Id`（UUID）。只接收 v2 结构化任务，已发布的旧客户端仍须保留原有服务。下列为合成请求体示例。

```json
{"task":"translate","promptVersion":"v1","input":{"text":"Hello."}}
```

| 任务 | 主要输入 | 返回字段 |
| --- | --- | --- |
| `sense` | word、sentence | sense_zh、pos、可选 note |
| `paragraph_sense` | paragraph、words | 单词到释义的映射 |
| `translate` | text，最多 2000 字符 | translation_zh |
| `ocr_cleanup` | text，最多 6000 字符 | text |
| `contextual_translate` | targetPassage 与可选书籍上下文 | translation_zh |
| `passage_explain` | targetPassage 与可选书籍上下文 | core_meaning、role_in_context、key_points |

最后两项支持顶层 `"stream":true`。服务将上游内容增量转为 SSE 的 `delta` 帧，只转发白名单内的 token 计数。在收到上游结束标记并通过最终 JSON 检查后，才会发送 `[DONE]`。若此前出现错误，已开始发送的流会断开。客户端断开会触发上游取消。

## 配置

通过服务管理器从访问受限的配置文件注入环境变量。密钥不应写入源代码、示例文件、命令行或日志。启动时缺少必填参数、使用旧模型别名或将两种密钥设为相同值，进程会退出。

| 环境变量 | 用途或默认值 |
| --- | --- |
| `APP_SECRET_SHA256` | 北京实例只保存随机客户端令牌的 SHA-256 小写十六进制摘要。兼容本地测试使用的明文 `APP_SECRET`，二者只能选一个。客户端内置值可以被提取，不能单独承担账号鉴权 |
| `DEEPSEEK_API_KEY` | 必填，仅置于服务端 |
| `DEEPSEEK_MODEL` | 必填，使用实际已开通的 `deepseek-` 开头的型号，须支持 JSON 输出、SSE 和关闭思考模式。拒绝 `deepseek-chat`、`deepseek-reasoner` |
| `PORT` | 18771 |
| `MAX_CONCURRENCY` | 8 |
| `RATE_LIMIT_PER_MINUTE` | 每 IP 每分钟 90 次，含无效鉴权 |
| `RATE_LIMIT_PER_DAY` | 每个安装编号和每个 IP 各 300 次 |
| `GLOBAL_DAILY_CAP` | 单进程每个 UTC 日最多 5000 次有效请求 |

请求体上限 64 KiB，上游响应上限 512 KiB，单次生成最多 800 tokens。普通请求总等待上限 13 秒，流式请求总等待上限 45 秒。长文本可能触及输出上限。每日计数在发起上游请求前扣减，失败也计入。计数仅保存在进程内，重启会清空，多实例各自计数。若需严格控制费用，应结合供应商预算与共享计数存储。

## 验证

在本目录执行 `node --test test/http.test.js test/proxy.test.js`。测试仅使用合成内容、占位密钥和 127.0.0.1 临时端口，双端回环模拟客户端与上游，无需访问外网。
