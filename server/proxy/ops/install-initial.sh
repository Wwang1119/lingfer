#!/bin/bash
# Initial private installation only. No network changes or overwrite of existing deployments.
set -euo pipefail
cd "$(dirname "$0")/.."
root=/opt/lingfer-proxy
conf=/etc/lingfer-proxy
unit=/etc/systemd/system/lingfer-proxy.service
test "$(id -u)" = 0
for new in "$root" "$conf" "$unit"; do
  if [[ -e "$new" || -L "$new" ]]; then echo "Existing installation: $new" >&2; exit 1; fi
done
[[ "$1" =~ ^[0-9a-f]{64}$ ]]
[[ "$(./node -v)" == v24.24.0 ]]
! ss -H -ltn 'sport = :18771' | grep -q . || exit 2
./node --test server/proxy/test/*.test.js
install -d -m 755 "$root" "$root/releases" "$root/releases/initial" "$root/releases/initial/prompts"
install -m 755 node "$root/node"
install -m 644 server/proxy/{index,http,ecs}.js "$root/releases/initial/"
install -m 644 server/proxy/prompts/*.txt "$root/releases/initial/prompts/"
ln -s releases/initial "$root/current"
install -m 644 ops/api.lingfer.cn.routes.conf "$root/"
install -m 700 ops/activate.py "$root/"
install -d -m 700 "$conf" "$conf/keys"
(umask 077; printf 'APP_SECRET_SHA256=%s\n' "$1" > "$conf/client.env")
systemd-analyze verify ops/lingfer-proxy.service
install -m 644 ops/lingfer-proxy.service "$unit"
systemctl daemon-reload
systemctl enable --now lingfer-proxy.service
