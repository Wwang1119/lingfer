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

## 5. 备份与离线恢复

新库或旧库迁移成功后，服务会在主库旁创建独立的 `<db>.erasures.sqlite3`。每次删除账号或云端学习副本，先提交独立删除记录，再提交主库。只记录随机账号 ID、时间、替换代次与序号。恢复旧快照时，使用**当前最新**的删除记录重放，撤销备份中的会话、同步授权与验证码。日常重启也会核对并补做中断的清理。

1. 迁移前先保存原始只读副本。迁移完成后创建新基线。恢复工具会拒绝缺少恢复标识的旧版备份。两个数据库均使用 SQLite 在线备份接口，每次给出新的目标文件。快照工具不覆盖现有文件。
2. 主库和删除记录需要独立保管、加密和异地留存。每次删除应尽快独立持久化最新记录。下例为本机演练，`KEY_FILE` 指向单独保管、权限为 0600 的 32 字节二进制密钥文件，不在参数中传递密钥内容。`WORK`、`OFFLINE` 和 `RESTORE` 为已创建的私有工作目录、独立备份目录及全新的还原目录。
3. 恢复前停止写入，确认删除记录覆盖最后一次已确认的删除。恢复工具会核对绑定标识和已知事件序号。**同时回滚主库和删除记录会丢失后续删除证据**。无法确认独立记录的最新性时保持离线。先核对恢复结果和目录权限，再切换服务的数据库路径。禁止直接用旧快照覆盖运行中的主库。
4. 在确定正式备份周期和数据保留期限后再开放试点。现有部署清单不自动上传、轮转快照或托管密钥。临时明文目录按部署环境的受控清理流程处理。不要把邮件、访问令牌、正文或备份内容写入日志。

```sh
python3 -B -m server.auth.backup backup --src "$DB" --dst "$WORK/snapshot.db"
node tool/sync_contract/snapshot.mjs seal "$WORK/snapshot.db" "$OFFLINE/main.bin" "$KEY_FILE"

# 删除记录独立保管，恢复时必须选择最新一份
python3 -B -m server.auth.backup backup --src "$DB.erasures.sqlite3" --dst "$WORK/latest.db"
node tool/sync_contract/snapshot.mjs seal "$WORK/latest.db" "$OFFLINE/latest.bin" "$KEY_FILE"

# 仅在隔离的新目录内解密与还原
node tool/sync_contract/snapshot.mjs open "$OFFLINE/main.bin" "$RESTORE/input.db" "$KEY_FILE"
node tool/sync_contract/snapshot.mjs open "$OFFLINE/latest.bin" "$RESTORE/events.db" "$KEY_FILE"
python3 -B -m server.auth.backup restore --src "$RESTORE/input.db" \
  --latest-ledger "$RESTORE/events.db" --dst "$RESTORE/restored.sqlite3"
python3 -B -m server.auth.backup verify --db "$RESTORE/restored.sqlite3"
```

## 6. 学习同步内部验证

服务端 `AUTH_ENABLE_LEARNING_SYNC` 和客户端构建参数 `LINGFER_LEARNING_SYNC` 默认关闭。客户端还需要有效的账号服务地址、已验证的登录会话与该会话的明确授权。正式打包检查拒绝打开试点开关。内测环境的反向代理需要单独核对同步路由、请求大小、日志脱敏和限流。协议头为 `X-Lingfer-Sync: 1`，全程复用账号访问凭据。

| 请求 | 作用 |
| --- | --- |
| `GET /v1/sync/status` | 读取该会话的授权和账号代次 |
| `POST /v1/sync/enable` | 核对所见代次，独立选择例句和位置 |
| `POST /v1/sync/disable` | 撤销本会话同步授权，保留云端对象 |
| `POST /v1/sync/push` | 最多 32 项、256 KiB，逐项返回回执或冲突 |
| `GET /v1/sync/pull` | 代次绑定的游标，每次最多 64 项，首次拉取省略游标 |
| `DELETE /v1/sync/cloud` | 要求确认和当前代次。删除学习副本并换代，所有设备重新授权 |

校验与压测见[本机演练报告](../../tool/sync_contract/README.md)。客户端单独关闭同步可停止发送。退出登录会切回游客书架。停用服务端开关不影响本机阅读与学习。
