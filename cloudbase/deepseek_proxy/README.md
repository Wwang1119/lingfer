# 语渡 Lingfer · DeepSeek 代理

[index.js](index.js) 是腾讯 CloudBase HTTP 云函数：校验共享口令 `X-App-Secret` 与设备安装标识 `X-Install-Id`，按单设备 / IP 与全局预算执行每日限流后，再转发到 DeepSeek `/chat/completions`。

## 服务端环境变量

| 环境变量 | 默认值 | 用途 |
| --- | --- | --- |
| `DEEPSEEK_API_KEY` | 必填 | DeepSeek API 密钥，仅在服务端配置 |
| `APP_SECRET` | 必填 | 与客户端共享的访问口令（请求头 `X-App-Secret`） |
| `RATE_LIMIT_PER_DAY` | `300` | 单安装 ID（`日期 + X-Install-Id`）及单 IP（`日期 + IP`）每日最大请求数 |
| `GLOBAL_DAILY_CAP` | `5000` | 全服务每日最大请求总上限，超出后直接拒绝请求以保护预算 |

在 CloudBase 运行时会自动使用云数据库集合 `proxy_rate_limits` 持久化计数；本地开发与单元测试回退为内存计数。模型固定锁定为 `deepseek-chat`，且服务端强制限制 `max_tokens <= 800`。

## 状态码约定

- `200`：健康检查（GET）或模型正常响应。
- `204`：CORS 预检（OPTIONS）。
- `400`：缺少 `X-Install-Id`、UUID 格式不合法，或请求体 JSON 不符合规范。
- `401`：缺少 `X-App-Secret` 或口令不匹配。
- `429`：当前安装 ID 或客户端 IP 超过当日 `RATE_LIMIT_PER_DAY` 限额。
- `500`：服务端未配置 `DEEPSEEK_API_KEY`。
- `502`：请求上游模型失败或超时。
- `503`：当日全局调用次数达到 `GLOBAL_DAILY_CAP` 预算上限。

## 本地自动测试与语法检查

```bash
node --check cloudbase/deepseek_proxy/index.js
node --test cloudbase/deepseek_proxy/test/proxy.test.js
```

## curl 验证步骤

本地启动测试服务（如 `PORT=8787 RATE_LIMIT_PER_DAY=2 GLOBAL_DAILY_CAP=3 APP_SECRET=dev-secret DEEPSEEK_API_KEY=sk-xxx node cloudbase/deepseek_proxy/dev-server.js`）或指向已部署地址 `$PROXY_URL`：

1. **缺少或非法 `X-Install-Id`（预期返回 `400`）**：
   ```bash
   curl -i -X POST "$PROXY_URL" \
     -H "Content-Type: application/json" \
     -H "X-App-Secret: $APP_SECRET" \
     -d '{"messages":[{"role":"user","content":"hello"}]}'
   ```

2. **超过单设备 / 单 IP 每日限额（当 `RATE_LIMIT_PER_DAY=2` 时第 3 次返回 `429`）**：
   ```bash
   for i in 1 2 3; do
     curl -s -o /dev/null -w "req $i -> HTTP %{http_code}\n" -X POST "$PROXY_URL" \
       -H "Content-Type: application/json" \
       -H "X-App-Secret: $APP_SECRET" \
       -H "X-Install-Id: 550e8400-e29b-41d4-a716-446655440000" \
       -d '{"messages":[{"role":"user","content":"hello"}]}'
   done
   ```

3. **超过全局每日预算上限（当 `GLOBAL_DAILY_CAP=3` 时第 4 次换新设备与 IP 仍返回 `503`）**：
   ```bash
   curl -i -X POST "$PROXY_URL" \
     -H "Content-Type: application/json" \
     -H "X-App-Secret: $APP_SECRET" \
     -H "X-Install-Id: 6ba7b810-9dad-11d1-80b4-00c04fd430c8" \
     -H "X-Forwarded-For: 203.0.113.9" \
     -d '{"messages":[{"role":"user","content":"hello"}]}'
   ```
