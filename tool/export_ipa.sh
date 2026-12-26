#!/bin/sh
set -eu

TEAM_ID="${APPLE_TEAM_ID:?请先设置环境变量 APPLE_TEAM_ID}"
ARCHIVE_PATH="${ARCHIVE_PATH:-build/ios/archive/Runner.xcarchive}"
EXPORT_PATH="${EXPORT_PATH:-build/ios/ipa}"
if [ -z "${EXPORT_OPTIONS_PATH:-}" ]; then
  scratch="$(mktemp -d)"
  trap 'rm -rf "$scratch"' EXIT
  EXPORT_OPTIONS_PATH="$scratch/ExportOptions.plist"
fi

mkdir -p "$(dirname "$ARCHIVE_PATH")" "$EXPORT_PATH"
python3 -B tool/mobile_build.py ios-config --mode=release
unset APP_SECRET DEEPSEEK_API_KEY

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
