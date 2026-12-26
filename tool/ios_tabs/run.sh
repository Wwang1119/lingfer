#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
scratch="$(mktemp -d)"
trap 'rm -r "$scratch"' EXIT
swiftc ios/Runner/LingferTabScrub.swift tool/ios_tabs/main.swift -o "$scratch/tabs"
"$scratch/tabs"
