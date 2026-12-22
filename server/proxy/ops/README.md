# api.lingfer.cn 路由启用说明

仅在备案批准、域名和 TLS 证书核验完成后启用。片段本身不创建监听端口，也不配置 DNS 或证书。

1. 先在 ECS 本机检查两个服务的 `GET /healthz`。账号服务和 AI 代理应分别只监听 `127.0.0.1:8787` 和 `127.0.0.1:18771`。确认账号服务设置 `AUTH_TRUST_PROXY_HEADERS=true`，使其按 Nginx 覆写的来源地址限流。若前面还有 CDN 或负载均衡，先为可信代理配置真实 IP。
2. 将片段保存到 `/etc/nginx/snippets/api.lingfer.cn.routes.conf`，在独立的 `api.lingfer.cn` HTTPS `server` 块中加入 `include /etc/nginx/snippets/api.lingfer.cn.routes.conf;`。避免重复或冲突的路由，不开启请求调试日志。
3. 用 `sudo nginx -t` 检查，成功后才执行 `sudo systemctl reload nginx`。用合成数据验证登录、翻译和流式输出。确认外部访问 `/healthz` 与 `/v1/healthz` 均返回 404。若有异常，恢复原配置，重新检查后再重载。

账号接口限 16 KiB，保留邮箱验证码、刷新、登出及查询和删除账号。新版 AI 客户端使用 `https://api.lingfer.cn/v1/ai`，仅接受 POST 和 64 KiB 以内的 v2 JSON。所有接口均不接受非空查询参数。旧版客户端继续使用原服务。

## 初始安装与运行

`install-initial.sh` 只供全新 Ubuntu ECS 初次安装，已部署的实例不要重复执行。安装包根目录包含经过官方校验的 Node.js 24.24.0 Linux x64 可执行文件 `node`、本目录的副本 `ops/`，以及 `server/proxy/` 的 index.js、http.js、ecs.js、prompts 和 test。安装参数为独立随机客户端令牌的 SHA-256 小写十六进制摘要。不要将私有配置或明文令牌放入部署包。

systemd 通过 `ecs.js` 运行本机 HTTP 服务。没有密钥时 /healthz 和 /v1/ai 均返回 503。仅在服务器终端通过 `/opt/lingfer-proxy/activate.py` 交互输入 DeepSeek API Key，程序验证官方模型列表后保存到仅管理员可读的文件。systemd 将 keys 目录下名为 deepseek 的文件交付为 keys_deepseek，已在目标机上用模拟凭证验证。服务就绪后仍须验证真实翻译、流式响应及额度。不要将模型密钥用于客户端 APP_SECRET。
