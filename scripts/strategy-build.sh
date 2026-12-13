#!/usr/bin/env bash
# Run via laptop SSH as root against an exact, already provisioned host base.
set -euo pipefail
rev=$1
[[ $rev =~ ^[0-9a-f]{40}$ ]]
case $(hostname) in
  aliyun) site=sha; gateway=QMT_JUNZHI_LIVE; rpc=172.21.11.246 ;;
  ovh) site=sin; gateway=BINANCE_SPOT_LIVE; rpc=127.0.0.1 ;;
  *) exit 1 ;;
esac
root=/var/lib/strategy-releases/$rev
base=$2
[[ $base =~ ^/[a-zA-Z0-9./_-]+$ ]]
if [[ $site == sin ]]; then
  cp trading-mcp{,-endpoint}.nix "$root/"
  sed "s|../../secrets/|$base/secrets/|g" trading-server.nix > "$root/trading-server.nix"
fi
system=$(nix --offline build --no-link --print-out-paths --impure --expr "
let
  flake = builtins.getFlake \"path:$base\";
  old = flake.nixosConfigurations.$(hostname);
  mod = import $root/production/module.nix {
    revision = \"$rev\";
    depId = \"b8679893\";
    site = \"$site.dsoleaf.top\";
    issuer = \"https://dsoleaf.top/auth\";
    gateway = \"$gateway\";
    rpcHost = \"$rpc\";
  };
in (old.extendModules { modules = [ mod ] ++ (if \"$site\" == \"sin\" then [
  { disabledModules = [ (flake.outPath + \"/modules/services/trading-server.nix\") (flake.outPath + \"/modules/services/trading-mcp.nix\") ]; }
  $root/trading-server.nix
  $root/trading-mcp.nix
] else []); }).config.system.build.toplevel")
ln -sfn "$system" "/nix/var/nix/gcroots/strategy-$rev"
echo "$system"
"$system/bin/switch-to-configuration" dry-activate
