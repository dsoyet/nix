# Installed by the laptop from the same pinned Git revision as the runtime.
{ revision, hash, site, gateway, rpcHost }:
let
  source = builtins.fetchTarball {
    url = "https://codeload.github.com/dsoyet/strategy-server/tar.gz/${revision}";
    sha256 = hash;
  };
in import "${source}/production/module.nix" {
  inherit revision site gateway rpcHost;
  issuer = "https://dsoleaf.top/auth";
  depId = "b8679893";
}
