#!/usr/bin/env bash
# Activate only the QMT MCP unit and the matching OAuth resource/client changes.
set -euo pipefail
[[ $(id -u) == 0 ]]
closure=$1
[[ $closure == /nix/store/*-nixos-system-aliyun-* ]]
units=$closure/etc/systemd/system
root=/nix/var/nix/gcroots/trading-mcp-junzhi
old_root=$(readlink "$root")
control=/etc/systemd/system.control
mcp=$control/trading-mcp.service.d/50-junzhi-nix.conf
auth=$control/authelia-main.service.d/50-junzhi-oauth.conf
caddy=$control/caddy.service.d/zz-junzhi-oauth.conf
[[ -f $mcp && ! -e $auth && ! -e $caddy ]]

mcp_start=$(grep '^ExecStart=' "$units/trading-mcp.service")
auth_start=$(grep '^ExecStart=' "$units/authelia-main.service")
read -r auth_bin _ auth_configs <<< "${auth_start#ExecStart=}"
IFS=, read -r auth_base source_clients jwks <<< "$auth_configs"
active_config=$(systemctl show -P ExecStart authelia-main.service)
[[ $active_config == *"$source_clients"* && $active_config == *"$jwks"* ]]
active_auth_base=$(sed -n 's/^.*--config \([^, ]*\),.*$/\1/p' <<< "$active_config")
[[ -f $active_auth_base && -f $auth_base ]]
caddy_bin=$(systemctl show -P ExecStart caddy.service | sed -n 's/^.*path=\([^ ]*\) ;.*$/\1/p')
python=$(find /var/lib/trading-mcp/venvs -maxdepth 3 -name python -print -quit)
[[ -x $python && -x $auth_bin && -x $caddy_bin ]]

working=$(mktemp -d /etc/trading-mcp-cn/.activation-XXXXXX)
cp -p "$mcp" "$working/previous-mcp.conf"
auth_dir=/var/lib/authelia-main/qmt-oauth
caddy_dir=/etc/caddy-qmt
install -d -m 0750 -o root -g authelia-main "$auth_dir"
install -d -m 0755 "$caddy_dir"
trap 'rm -rf -- "$working"' EXIT
"$python" - "$closure" "$source_clients" "$auth_dir" "$caddy_dir" "$active_auth_base" "$auth_base" <<'PY'
import json
import sys
from pathlib import Path

closure, source_clients, auth_dir, caddy_dir, active_auth, candidate_auth = map(Path, sys.argv[1:])
endpoint = "https://sha.dsoleaf.top/mcp/trading"
scopes = ["order:preview", "order:submit", "order:cancel"]
candidate = (closure / "etc/caddy/caddy_config").read_text().splitlines()
active = Path("/etc/caddy/caddy_config").read_text().splitlines()
marker = f'"resource":"{endpoint}"'
old = [i for i, line in enumerate(active) if marker in line]
new = [line for line in candidate if marker in line]
assert len(old) == len(new) == 1 and all(scope in new[0] for scope in scopes)
active[old[0]] = new[0]
(caddy_dir / "Caddyfile").write_text("\n".join(active) + "\n")

config = json.loads(source_clients.read_text())
clients = config["identity_providers"]["oidc"]["clients"]
target, = [client for client in clients if client["client_id"] == "trading-cn-chatgpt"]
assert target["audience"] == [endpoint] and target["authorization_policy"] == "trading-cn-owner"
target["scopes"] = list(dict.fromkeys(target["scopes"] + scopes))
path = auth_dir / "clients.json"
path.touch(mode=0o600)
path.write_text(json.dumps(config))

oauth_policy = active_auth.read_text()
new_policy = candidate_auth.read_text()
header = "    scopes:\n"
scope_lines = "".join(f"      {scope}:\n        claims: []\n" for scope in scopes)
assert oauth_policy.count(header) == 1 and all(f"      {scope}:\n" in new_policy for scope in scopes)
assert all(f"      {scope}:\n" not in oauth_policy for scope in scopes)
path = auth_dir / "config.yml"
path.touch(mode=0o600)
path.write_text(oauth_policy.replace(header, header + scope_lines))
PY
chown authelia-main:authelia-main "$auth_dir/clients.json" "$auth_dir/config.yml"
chmod 0400 "$auth_dir/clients.json" "$auth_dir/config.yml"
chmod 0644 "$caddy_dir/Caddyfile"

# The active and candidate Authelia configuration use the same existing issuer,
# JWKS and credentials. Validate using the current service environment.
auth_arg=$auth_dir/config.yml,$auth_dir/clients.json,$jwks
"$python" - "$auth_bin" "$auth_arg" "$(systemctl show -P MainPID authelia-main.service)" <<'PY'
import os
import subprocess
import sys
from pathlib import Path

binary, config, pid = sys.argv[1:]
raw = Path("/proc", pid, "environ").read_bytes()
env = dict(os.fsdecode(pair).split("=", 1) for pair in raw.split(b"\0") if b"=" in pair)
subprocess.run([binary, "validate-config", "--config", config], env=env, check=True)
PY
sudo -n -u caddy "$caddy_bin" validate --config "$caddy_dir/Caddyfile" --adapter caddyfile

install -d -m 0755 "$(dirname "$auth")" "$(dirname "$caddy")"
rollback() {
    install -m 0644 "$working/previous-mcp.conf" "$mcp"
    rm -f -- "$auth" "$caddy"
    ln -sfn -- "$old_root" "$root"
    systemctl daemon-reload
    systemctl restart authelia-main.service trading-mcp.service
    systemctl reload caddy.service
}
trap rollback ERR
ln -sfn -- "$closure" "$root"
printf '[Service]\nExecStart=\nExecStart=%s --config %s\n' "$auth_bin" "$auth_arg" > "$auth"
printf '[Service]\nExecStart=\nExecStart=%s run --config %s/Caddyfile --adapter caddyfile\nExecReload=\nExecReload=%s reload --config %s/Caddyfile --adapter caddyfile --force\n' \
    "$caddy_bin" "$caddy_dir" "$caddy_bin" "$caddy_dir" > "$caddy"
{
    printf '%s\n' '[Service]' 'ExecStart=' "$mcp_start" 'LoadCredential='
    grep -E '^LoadCredential=|^Environment="TRADING_MCP_' "$units/trading-mcp.service"
} > "$mcp"
chmod 0644 "$auth" "$caddy" "$mcp"
systemctl daemon-reload
systemctl restart authelia-main.service trading-mcp.service
systemctl reload caddy.service
healthy=0
for attempt in {1..40}; do
    if systemctl is-active --quiet trading-mcp.service &&
       curl --fail --silent --max-time 3 http://127.0.0.1:18865/healthz >/dev/null &&
       curl --fail --silent --max-time 4 https://dsoleaf.top/auth/.well-known/openid-configuration >/dev/null &&
       curl --fail --silent --max-time 4 https://sha.dsoleaf.top/.well-known/oauth-protected-resource/mcp/trading |
           grep -q 'order:submit'; then
        healthy=1
        break
    fi
    sleep 2
done
[[ $healthy == 1 ]]
trap - ERR
printf '%s\n' "$closure"
