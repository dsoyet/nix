#!/usr/bin/env bash
# Apply only the Trading MCP service from a previously built Aliyun closure.
set -euo pipefail
[[ $(id -u) == 0 ]]
closure=$1
[[ $closure == /nix/store/*-nixos-system-aliyun-* ]]
unit=trading-mcp.service
before=$(systemctl show -p FragmentPath --value "$unit")
after=$closure/etc/systemd/system/$unit
[[ -f "$before" && -f "$after" ]]
clean() { sed -E '/^ExecStart=|^LoadCredential=config\.toml:/d' "$1"; }
diff -u <(clean "$before") <(clean "$after")
exec_line=$(grep -E '^ExecStart=/nix/store/[^ ]+/bin/trading-mcp --config %d/config\.toml$' "$after")
credential=$(grep -E '^LoadCredential=config\.toml:/nix/store/[^ ]+-trading-mcp-cn\.toml$' "$after")
[[ -n $exec_line && -n $credential ]]
grep -q 'read_only = true' "${credential#LoadCredential=config.toml:}"
grep -q 'QMT_JUNZHI_LIVE' "${credential#LoadCredential=config.toml:}"
directory=/etc/systemd/system.control/$unit.d
dropin=$directory/50-junzhi-nix.conf
root=/nix/var/nix/gcroots/trading-mcp-junzhi
install -d -m 0755 "$directory"
prior_closure=
prior_dropin=
if [[ -e $dropin || -L $dropin || -L $root || -e $root ]]; then
    [[ -f $dropin && ! -L $dropin && -L $root ]]
    prior_closure=$(readlink -- "$root")
    [[ $prior_closure == /nix/store/*-nixos-system-aliyun-* ]]
    prior_dropin=$(mktemp "$directory/.junzhi-backup-XXXXXX")
    cp -p -- "$dropin" "$prior_dropin"
fi
temporary=$(mktemp "$directory/.junzhi-XXXXXX")
rollback() {
    rm -f -- "$temporary"
    if [[ -n $prior_dropin ]]; then
        mv -T -- "$prior_dropin" "$dropin"
        ln -sfn -- "$prior_closure" "$root"
    else
        rm -f -- "$dropin" "$root"
    fi
    systemctl daemon-reload
    systemctl restart "$unit"
}
trap rollback ERR
ln -sfn -- "$closure" "$root"
printf '%s\n' '[Service]' 'ExecStart=' "$exec_line" 'LoadCredential=' "$credential" > "$temporary"
chmod 0644 "$temporary"
mv -T -- "$temporary" "$dropin"
systemctl daemon-reload
systemctl restart "$unit"
healthy=0
for attempt in {1..40}; do
    if systemctl is-active --quiet "$unit" &&
       [[ $(curl --silent --max-time 2 --output /dev/null --write-out '%{http_code}' http://127.0.0.1:18865/mcp) == 401 ]]; then
        healthy=1
        break
    fi
    sleep 2
done
[[ $healthy == 1 ]]
trap - ERR
if [[ -n $prior_dropin ]]; then
    rm -f -- "$prior_dropin"
fi
printf '%s\n' "$closure" "$dropin"
