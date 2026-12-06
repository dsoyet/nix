#!/usr/bin/env bash
set -euo pipefail

cd -- "$(dirname -- "$0")/.."
nix flake check --no-write-lock-file "$@"

for host in aliyun ovh; do
  target=".#nixosConfigurations.${host}.config.system.build.toplevel"
  nix eval --raw --no-write-lock-file "$@" "${target}.drvPath"
  printf '\n'
  nix build --no-link --print-out-paths --no-write-lock-file "$@" "$target"
done
