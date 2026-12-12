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
system=$(nix --offline build --no-link --print-out-paths --impure --expr "
let
  old = (builtins.getFlake \"path:$base\").nixosConfigurations.$(hostname);
  mod = import $root/production/module.nix {
    revision = \"$rev\";
    depId = \"b8679893\";
    site = \"$site.dsoleaf.top\";
    issuer = \"https://dsoleaf.top/auth\";
    gateway = \"$gateway\";
    rpcHost = \"$rpc\";
  };
in (old.extendModules { modules = [ mod ]; }).config.system.build.toplevel")
ln -sfn "$system" "/nix/var/nix/gcroots/strategy-$rev"
echo "$system"
"$system/bin/switch-to-configuration" dry-activate
