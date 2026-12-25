#!/bin/sh
# 语渡双端候选构建参数预检（AI1 · 核对打包配置）
# 用法：
#   ./tool/check_build_config.sh --mode=release   # 正式发布包（强制校验代理参数并禁止开启调试通道）
#   ./tool/check_build_config.sh --mode=candidate # 内测候选包（校验已提供的代理参数并防止模型密钥混入客户端）
set -eu

MODE="release"
for arg in "$@"; do
  case "$arg" in
    --mode=release) MODE="release" ;;
    --mode=candidate) MODE="candidate" ;;
    *) echo "未知参数：$arg（支持 --mode=release 或 --mode=candidate）" >&2; exit 2 ;;
  esac
done

PROXY_URL="${DEEPSEEK_PROXY_URL:-}"
APP_SECRET_VALUE="${APP_SECRET:-}"
AUTH_URL="${AUTH_BASE_URL:-}"
DEV_CHANNEL="${LINGFER_DEV_CHANNEL:-false}"
EXPECT_ONLINE_AI="${EXPECT_ONLINE_AI:-true}"
MIN_FREE_DISK_MB="${MIN_FREE_DISK_MB:-4096}"

FREE_DISK_MB="$(df -Pk . | awk 'NR==2 {print int($4 / 1024)}')"
if [ -n "$FREE_DISK_MB" ] && [ "$FREE_DISK_MB" -lt "$MIN_FREE_DISK_MB" ]; then
  echo "打包检查失败：当前可用磁盘仅 ${FREE_DISK_MB} MB（至少需要 ${MIN_FREE_DISK_MB} MB），请先清理旧构建缓存再出包。" >&2
  exit 1
fi

PUBSPEC_VERSION="$(awk '/^version:[[:space:]]*/ {print $2; exit}' pubspec.yaml 2>/dev/null || echo unknown)"
GIT_SHORT_SHA="$(git rev-parse --short=7 HEAD 2>/dev/null || echo unknown)"

if [ "$MODE" = "release" ] && [ "$DEV_CHANNEL" = "true" ]; then
  echo "打包检查失败：正式发布包必须关闭 LINGFER_DEV_CHANNEL 调试入口。" >&2
  exit 1
fi

if [ "$MODE" = "release" ] || [ "$EXPECT_ONLINE_AI" = "true" ]; then
  if [ -z "$PROXY_URL" ]; then
    echo "打包检查失败：联网释义已启用，但缺少 DEEPSEEK_PROXY_URL。" >&2
    exit 1
  fi
  if [ -z "$APP_SECRET_VALUE" ]; then
    echo "打包检查失败：联网释义已启用，但缺少客户端口令 APP_SECRET。" >&2
    exit 1
  fi
fi

if [ -n "$PROXY_URL" ]; then
  case "$PROXY_URL" in
    https://*) ;;
    *) echo "打包检查失败：DEEPSEEK_PROXY_URL 必须为 HTTPS 地址（当前：$PROXY_URL）。" >&2; exit 1 ;;
  esac
  if [ "$MODE" = "release" ] && [ "$PROXY_URL" != "https://api.lingfer.cn/v1/ai" ]; then
    echo "打包检查失败：正式包的 DEEPSEEK_PROXY_URL 必须是 https://api.lingfer.cn/v1/ai。" >&2
    exit 1
  fi
fi

if [ -n "$APP_SECRET_VALUE" ]; then
  case "$APP_SECRET_VALUE" in
    [sS][kK]-*|[sS][kK]_*|*[![:graph:]]*|YOUR-CLIENT-ACCESS-TOKEN)
      echo "打包检查失败：APP_SECRET 应为独立客户端令牌，禁止使用模型密钥（sk-...）、空白字符或示例占位符。" >&2
      exit 1 ;;
  esac
  if [ -n "${DEEPSEEK_API_KEY:-}" ] && [ "$APP_SECRET_VALUE" = "${DEEPSEEK_API_KEY:-}" ]; then
    echo "打包检查失败：APP_SECRET 与服务端 DEEPSEEK_API_KEY 必须分开设置，模型密钥只允许保存在服务端。" >&2
    exit 1
  fi
fi

case "$AUTH_URL" in
  ""|https://api.lingfer.cn) ;;
  *)
    if [ "$MODE" = "release" ]; then
      echo "打包检查失败：正式包 AUTH_BASE_URL 只能留空或设为 https://api.lingfer.cn。" >&2
      exit 1
    fi ;;
esac

echo "打包配置检查通过（mode=${MODE}, version=${PUBSPEC_VERSION}, commit=${GIT_SHORT_SHA}, freeDisk=${FREE_DISK_MB}MB, proxy=${PROXY_URL:-none}, auth=${AUTH_URL:-hidden}, devChannel=${DEV_CHANNEL}）。"
