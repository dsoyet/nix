source:
{ lib, pkgs, ... }:
{
  services.trading-mcp.package = (import ../../packages/python-locked { inherit pkgs; }).application {
    name = "trading-mcp";
    inherit source;
    subdir = "servers/trading/src";
    module = "trading_mcp.server";
    manifest = ../../packages/python-locked/mcp.json;
    lockHash = "f5ba2fb7e6f55411a34d7f4be724b50cee1a95155781c1f8e997b2070cc5cd03";
  };
  # The upstream module still defaults to uv and writable per-release environments.
  systemd.services.trading-mcp.serviceConfig = {
    StateDirectory = lib.mkForce [ "trading-mcp" ];
    CacheDirectory = lib.mkForce [ ];
    ExecPaths = lib.mkForce [ ];
  };
}
