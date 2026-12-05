# 语渡 Lingfer · 服务端代理 v2 (`server/proxy/`)

由 `cloudbase/deepseek_proxy/` 迁移升级（`T3.1`）：所有提示词与 JSON 结构校验均收敛在服务端，客户端只提交 `{task, promptVersion, input}`。同时向后兼容 v1 `{messages}` 请求格式。

## 支持的任务 (`task`)

| 任务名 | 输入 `input` | 服务端校验后的输出 | 提示词文件 |
| --- | --- | --- | --- |
| `sense` | `{word, sentence}` | `{sense_zh (<=20字), pos, note?}` | `prompts/sense.v1.txt` |
| `translate` | `{text (<=2000字符)}` | `{translation_zh}` | `prompts/translate.v1.txt` |
| `ocr_cleanup` | `{text}` | `{text}` | `prompts/ocr_cleanup.v1.txt` |

其他任意 `task` 返回 `400`；上游返回非合法 JSON 或字段超长时服务端拦截并返回 `502`。限流策略（`X-Install-Id` + IP 默认每日 300 次、全局每日上限 5000 次）与第 0 阶段一致。
