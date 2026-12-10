#!/usr/bin/env bash
# Update the existing Shanghai MCP unit while retaining the active OAuth resource.
set -euo pipefail
[[ $(id -u) == 0 ]]
closure=$1
[[ $closure == /nix/store/*-nixos-system-aliyun-* ]]
root=/nix/var/nix/gcroots/trading-mcp-junzhi
before=$(readlink "$root")
[[ $before == /nix/store/*-nixos-system-aliyun-* ]]
unit=trading-mcp.service
path=etc/systemd/system/$unit
dropin=/etc/systemd/system.control/$unit.d/50-junzhi-nix.conf
[[ -f $dropin && ! -L $dropin ]]

# These are the only lines the service override replaces. A change to a
# sandbox, service identity or socket requires the corresponding Nix activation.
clean() { sed -E '/^ExecStart=|^LoadCredential=|^Environment="TRADING_MCP_/d' "$1"; }
diff -u <(clean "$before/$path") <(clean "$closure/$path")
old_start=$(grep '^ExecStart=/' "$dropin")
new_start=$(grep '^ExecStart=/' "$closure/$path")
[[ $old_start == "$(grep '^ExecStart=/' "$before/$path")" ]]

prepare_runtime() {
    local previous=$1 target=$2 old_source new_source old_venv new_venv folder
    old_source=$(sed -n 's/.*uv sync --project \([^ ]*\).*/\1/p' "$previous")
    new_source=$(sed -n 's/.*uv sync --project \([^ ]*\).*/\1/p' "$target")
    old_venv=$(sed -n 's/.*PWD\/venvs\/\([^"]*\)".*/\1/p' "$previous")
    new_venv=$(sed -n 's/.*PWD\/venvs\/\([^"]*\)".*/\1/p' "$target")
    folder=/var/lib/trading-mcp/venvs
    # The service can also prepare a new environment from its locked dependencies.
    if [[ ! -f $folder/$new_venv/.ready && ! -e $folder/$new_venv ]] &&
       [[ ${old_venv#*-source-} == "${new_venv#*-source-}" && -f $folder/$old_venv/.ready ]] &&
       cmp -s "$old_source/uv.lock" "$new_source/uv.lock"; then
        sudo -n -u trading-mcp cp -a "$folder/$old_venv" "$folder/$new_venv"
    fi
}
old_runner=${old_start#ExecStart=}
new_runner=${new_start#ExecStart=}
prepare_runtime "${old_runner%% *}" "${new_runner%% *}"

backup=$(mktemp "${dropin%/*}/.qmt-previous-XXXXXX")
candidate=$(mktemp "${dropin%/*}/.qmt-next-XXXXXX")
cp -p "$dropin" "$backup"
{
    printf '%s\n' '[Service]' 'ExecStart=' "$new_start" 'LoadCredential='
    grep -E '^LoadCredential=|^Environment="TRADING_MCP_' "$closure/$path"
} > "$candidate"
chmod 0644 "$candidate"
rollback() {
    mv -T -- "$backup" "$dropin"
    rm -f -- "$candidate"
    ln -sfn -- "$before" "$root"
    systemctl daemon-reload
    systemctl restart "$unit"
}
trap rollback ERR
ln -sfn -- "$closure" "$root"
mv -T -- "$candidate" "$dropin"
systemctl daemon-reload
systemctl restart "$unit"
healthy=0
for attempt in {1..40}; do
    if systemctl is-active --quiet "$unit" &&
       curl --fail --silent --max-time 8 http://127.0.0.1:18865/healthz >/dev/null &&
       [[ $(curl --silent --max-time 5 --output /dev/null --write-out '%{http_code}' \
           https://sha.dsoleaf.top/mcp/trading) == 401 ]]; then
        healthy=1
        break
    fi
    sleep 2
done
[[ $healthy == 1 ]]
trap - ERR
rm -f -- "$backup"
printf '%s\n' "$closure"
