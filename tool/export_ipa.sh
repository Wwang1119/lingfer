#!/bin/sh
set -eu

PROXY_URL="${DEEPSEEK_PROXY_URL:?请先设置环境变量 DEEPSEEK_PROXY_URL}"
APP_SECRET_VALUE="${APP_SECRET:?请先设置环境变量 APP_SECRET}"
AUTH_URL="${AUTH_BASE_URL:-}"
TEAM_ID="${APPLE_TEAM_ID:?请先设置环境变量 APPLE_TEAM_ID}"
ARCHIVE_PATH="${ARCHIVE_PATH:-build/ios/archive/Runner.xcarchive}"
EXPORT_PATH="${EXPORT_PATH:-build/ios/ipa}"
EXPORT_OPTIONS_PATH="${EXPORT_OPTIONS_PATH:-/tmp/lingfer_export_options.plist}"

case "$AUTH_URL" in
  ""|https://*) ;;
  *) echo "AUTH_BASE_URL 必须使用 HTTPS。" >&2; exit 1 ;;
esac

mkdir -p "$(dirname "$ARCHIVE_PATH")" "$EXPORT_PATH"

flutter build ios --release --config-only \
  --dart-define=DEEPSEEK_PROXY_URL="$PROXY_URL" \
  --dart-define=APP_SECRET="$APP_SECRET_VALUE" \
  --dart-define=AUTH_BASE_URL="$AUTH_URL"

xcodebuild \
  -workspace ios/Runner.xcworkspace \
  -scheme Runner \
  -configuration Release \
  -archivePath "$ARCHIVE_PATH" \
  -destination "generic/platform=iOS" \
  archive

./tool/fix_ios_archive_symbols.sh "$ARCHIVE_PATH"

cat > "$EXPORT_OPTIONS_PATH" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "https://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key>
  <string>app-store-connect</string>
  <key>signingStyle</key>
  <string>automatic</string>
  <key>teamID</key>
  <string>${TEAM_ID}</string>
  <key>stripSwiftSymbols</key>
  <true/>
  <key>uploadSymbols</key>
  <true/>
</dict>
</plist>
EOF

xcodebuild \
  -exportArchive \
  -archivePath "$ARCHIVE_PATH" \
  -exportPath "$EXPORT_PATH" \
  -exportOptionsPlist "$EXPORT_OPTIONS_PATH" \
  -allowProvisioningUpdates

echo "IPA 已导出到：$EXPORT_PATH"
