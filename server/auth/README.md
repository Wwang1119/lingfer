# 语渡账号服务 (`server/auth`) · 北京 ECS 私测与部署说明

本服务实现语渡邮箱 6 位验证码登录、会话签发/刷新/撤销与 App 内删除账号（Apple 5.1.1(v)），采用 **Python 3 标准库 + SQLite (WAL)** 构建，无第三方包依赖，可直接运行于北京 ECS（Alibaba Cloud Linux / Ubuntu / Debian）与本地 macOS。

设置页仅在构建显式配置 `AUTH_BASE_URL` 时显示邮箱登录入口。iOS 导出脚本接受可选的 HTTPS 地址，备案等待期以回环或授权的私网环境验收。

本地回归：

```bash
python3 -m unittest discover -s server/auth/tests -v
flutter test test/features/auth/email_auth_flow_test.dart
```

## 发版隐私说明

账号功能启用时，设置页说明邮箱验证、会话及本地阅读数据的范围。上线前更新实际对外的隐私政策，披露收件邮箱由邮件服务处理、账号资料与会话凭据的保存及删除流程，以及书籍和学习记录在设备上的保存方式。

## 1. 接口清单

| 方法与路径 | 说明 |
| --- | --- |
| `GET /healthz` | 存活探测（不暴露密钥与配置） |
| `POST /v1/auth/email/challenges` | 请求 6 位验证码（10 分钟有效、60 秒重发冷却、持久化邮箱/IP/全局限流） |
| `POST /v1/auth/email/verify` | 原子校验并单次消费验证码，首次验证创建账号，再次验证登录原账号 |
| `GET /v1/me` | 凭 `Authorization: Bearer <access_token>` 查询当前脱敏账号信息 |
| `POST /v1/auth/refresh` | 原子轮换 `refresh_token`，签发新会话对 |
| `POST /v1/auth/logout` | 立即撤销当前会话 |
| `DELETE /v1/me` | 立即删除账号、清空关联会话与挑战摘要并记录无 PII 删除回执 |

## 2. ECS 实例 RAM 角色最小权限策略

在北京 ECS 绑定实例 RAM 角色，仅授予 DirectMail 单封发信权限：

```json
{
  "Version": "1",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "dm:SingleSendMail"
      ],
      "Resource": "*"
    }
  ]
}
```

服务通过 ECS IMDSv2 (`http://100.100.100.200/latest/api/token` + `/meta-data/ram/security-credentials/<role>`) 自动获取并缓存短期 STS 凭据（含 `SecurityToken`），无需在服务器上落盘长期 AccessKey。

## 3. 北京 ECS 私测部署步骤（备案等待期仅绑定回环）

1. **创建独立系统账户与目录**：
   ```bash
   sudo useradd --system --home-dir /var/lib/lingfer-auth --shell /usr/sbin/nologin lingfer-auth
   sudo mkdir -p /opt/lingfer /var/lib/lingfer-auth /etc/lingfer-auth
   sudo chown -R lingfer-auth:lingfer-auth /var/lib/lingfer-auth
   sudo chmod 0700 /var/lib/lingfer-auth /etc/lingfer-auth
   ```
2. **同步代码并生成独立密钥**：
   将仓库中的 `server/` 同步至 `/opt/lingfer/server/`，复制 `server/auth/.env.example` 到 `/etc/lingfer-auth/auth.env`（权限 `0600`），在示例的 4 个空字段中生成并填写独立随机密钥，填写已验证的 `DIRECTMAIL_ACCOUNT_NAME`，并配置 `AUTH_ALLOWED_TEST_EMAILS`（获授权测试邮箱白名单）。
   > 确认 `AUTH_BIND_HOST=127.0.0.1` 且 ECS 安全组**不开放** `8787` 或未备案的 `80/443` 公网端口。
3. **执行数据库迁移并启动服务**：
   ```bash
   sudo -u lingfer-auth python3 -m server.auth.backup migrate --db /var/lib/lingfer-auth/lingfer_auth.sqlite3
   sudo cp /opt/lingfer/server/auth/deploy/lingfer-auth.service /etc/systemd/system/
   sudo systemctl daemon-reload
   sudo systemctl enable --now lingfer-auth
   curl -sS http://127.0.0.1:8787/healthz
   ```

## 4. 私测访问路径（保留 ATS 与 TLS 校验）

- **开发机 + iOS 模拟器（SSH 本地回环隧道）**：
  ```bash
  ssh -N -L 127.0.0.1:18787:127.0.0.1:8787 <ecs-user>@<beijing-ecs-ip>
  flutter run --dart-define=AUTH_BASE_URL=http://127.0.0.1:18787
  ```
- **iOS 真机私测（DNS-01 真实证书 + 私有解析 + SSH 隧道）**：
  保留 `NSAllowsArbitraryLoads = false` 与严格证书校验：
  1. 用 Let's Encrypt DNS-01 为内测主机名（如 `auth-dev.example.com`）签发有效证书（不占用公网 80/443）。
  2. 在开发机本地用 Caddy/Nginx 监听局域网 IP 的高端口（如 `https://auth-dev.example.com:18443`）终结该真实证书，并反向代理至本机 SSH 隧道 `127.0.0.1:18787`。
  3. 将 `auth-dev.example.com` 在内网 DNS（或临时私有 A 记录，指向内网/Tailscale 私网 IP，绝不指向国内 ECS 公网 IP）解析至开发机私网地址。
  4. 真机运行：
     ```bash
     flutter run -d <iphone-device-id> --dart-define=AUTH_BASE_URL=https://auth-dev.example.com:18443
     ```

## 5. 在线备份、恢复与回滚

- **在线热备份与校验**：
  ```bash
  sudo -u lingfer-auth python3 -m server.auth.backup backup \
    --src /var/lib/lingfer-auth/lingfer_auth.sqlite3 \
    --dst /var/lib/lingfer-auth/backups/lingfer_auth_$(date +%Y%m%d_%H%M%S).sqlite3
  ```
- **回滚步骤**：
  1. 停止私测服务：`sudo systemctl stop lingfer-auth`
  2. 如需恢复备份库：校验备份 `python3 -m server.auth.backup verify --db <backup_file>` 后替换 `lingfer_auth.sqlite3`（同时移除旧 `-wal` / `-shm` 文件）并确保权限 `0600`。
  3. 客户端侧回滚：不传 `AUTH_BASE_URL` 构建或清空本地会话后，App 所有离线书架、生词、复习与现有腾讯云 SCF AI 代理均完全不受影响。
