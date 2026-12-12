#!/usr/bin/env bash
set -euo pipefail
[[ $(hostname) == aliyun ]]
bin=$(readlink -e /proc/$(systemctl show -P MainPID caddy)/exe)
old=/etc/caddy-qmt/Caddyfile
target=/etc/systemd/system.control/caddy.service.d/zzz-strategy.conf
[[ ! -e $target && $(grep -c '^sha.dsoleaf.top {' "$old") == 1 ]]
systemctl show -P ExecStart caddy | grep -Fq "$old"
file=/etc/caddy-strategy/Caddyfile
install -d /etc/caddy-strategy
sed "/^sha.dsoleaf.top {/r /var/lib/strategy-releases/$1/production/route.caddy" "$old" > "$file"
sudo -u caddy "$bin" validate --config "$file" --adapter caddyfile >/dev/null
trap 'rm -f "$target"; systemctl daemon-reload; systemctl reload caddy' ERR
printf '[Service]\nExecStart=\nExecStart=%s run --config %s --adapter caddyfile\nExecReload=\nExecReload=%s reload --config %s --adapter caddyfile --force\n' "$bin" "$file" "$bin" "$file" > "$target"
systemctl daemon-reload
systemctl reload caddy
test "$(curl --resolve sha.dsoleaf.top:443:127.0.0.1 -s -w '%{http_code}' -o /dev/null https://sha.dsoleaf.top/strategy/)" = 303
trap - ERR
