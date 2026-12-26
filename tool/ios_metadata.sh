#!/bin/sh
# Applied to the compiled plist only. Do not log the Dart defines.
set -eu
plist="${TARGET_BUILD_DIR}/${INFOPLIST_PATH}"
test -f "$plist" || { echo "Runner Info.plist is missing." >&2; exit 1; }
dev=false
revision=unknown
previous_ifs=$IFS
IFS=,
set -f
for token in ${DART_DEFINES:-}; do
  value=$(printf '%s' "$token" | /usr/bin/base64 -D 2>/dev/null) || continue
  case "$value" in
    LINGFER_DEV_CHANNEL=true) dev=true ;;
    LINGFER_DEV_CHANNEL=*) dev=false ;;
    LINGFER_GIT_SHA=*)
      candidate=${value#LINGFER_GIT_SHA=}
      if printf '%s' "$candidate" | /usr/bin/grep -Eq '^[a-f0-9]{7,40}$'; then
        revision=$candidate
      fi ;;
  esac
done
IFS=$previous_ifs
unset token value candidate
/usr/bin/plutil -replace LingferDevChannelEnabled -bool "$dev" "$plist"
/usr/bin/plutil -replace LingferBuildID -string "git-$revision-dev-$dev" "$plist"
