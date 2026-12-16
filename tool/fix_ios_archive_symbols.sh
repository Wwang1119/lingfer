#!/bin/sh
set -eu

ARCHIVE_PATH="${1:-/tmp/lingfer_ios_release/Runner.xcarchive}"
FRAMEWORKS_DIR="$ARCHIVE_PATH/Products/Applications/Runner.app/Frameworks"
DSYMS_DIR="$ARCHIVE_PATH/dSYMs"

if [ ! -d "$ARCHIVE_PATH" ]; then
  echo "Archive not found: $ARCHIVE_PATH" >&2
  exit 1
fi

mkdir -p "$DSYMS_DIR"

for fw_dir in "$FRAMEWORKS_DIR"/*.framework; do
  [ -d "$fw_dir" ] || continue
  fw_name="$(basename "$fw_dir")"
  bin_name="${fw_name%.framework}"
  fw_bin="$fw_dir/$bin_name"
  dsym_out="$DSYMS_DIR/$fw_name.dSYM"
  if [ -f "$fw_bin" ] && [ ! -d "$dsym_out" ]; then
    /usr/bin/dsymutil "$fw_bin" -o "$dsym_out"
    if [ -f "$dsym_out/Contents/Resources/DWARF/$bin_name" ]; then
      echo "Generated missing dSYM: $dsym_out"
      /usr/bin/dwarfdump --uuid "$fw_bin"
    fi
  fi
done
