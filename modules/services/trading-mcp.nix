{ pkgs, ... }:

let
  endpoint = import ./trading-mcp-endpoint.nix;
  rev = "ad5dceb3de095b9d2d335a8de3eefb31353e30ae";
  source = builtins.fetchTarball {
    url = "https://codeload.github.com/dsoyet/mcp/tar.gz/${rev}";
    sha256 = "1bsbki2ds6pqrp5gci7jgmjk8fbdifq5sfvskr1518rik82yccbr";
  };
  port = 18865;
  mcpConfig = (pkgs.formats.toml { }).generate "trading-mcp.toml" {
    order_socket = "/run/trading-orders/rpc.sock";
    order_gateway = "BINANCE_PORTFOLIO_LIVE";
    market_wait_seconds = 4;
    market_stale_seconds = 60;
    server = {
      name = "OVH Trading MCP";
      transport = "streamable-http";
      host = "127.0.0.1";
      inherit port;
    };
    rpc = {
      request_address = "tcp://127.0.0.1:4101";
      language = "en_US";
      timezone = "UTC";
    };
    permissions = {
      read_only = true;
      subscribe = true;
      track_trade_history = false;
      allowed_gateways = [ "BINANCE_SPOT_LIVE" "BINANCE_PORTFOLIO_LIVE" "IB_LIVE" ];
    };
    oauth = {
      inherit (endpoint) issuer resource;
      audience = endpoint.resource;
      jwks_url = "${endpoint.issuer}/jwks.json";
      client_id = endpoint.clientId;
      access_scope = endpoint.scope;
      read_scope_grants = [ "status:read" "market:read" "account:read" "position:read" "order:read" ];
    };
  };
  metadata = builtins.toJSON {
    inherit (endpoint) resource;
    authorization_servers = [ endpoint.issuer ];
    scopes_supported = [ endpoint.scope endpoint.previewScope "offline_access" ];
    bearer_methods_supported = [ "header" ];
  };
in
{
  imports = [ "${source}/deploy/nixos/trading-mcp.nix" ];

  services.trading-mcp = {
    enable = true;
    configFile = toString mcpConfig;
    inherit port;
  };
  systemd.services.trading-mcp = {
    after = [ "trading-server.service" ];
    wants = [ "trading-server.service" ];
    serviceConfig.SupplementaryGroups = [ "trading-server" ];
  };

  networking.firewall.allowedTCPPorts = [ 80 443 ];
  services.caddy = {
    enable = true;
    virtualHosts.${endpoint.host}.extraConfig = ''
      @oauthMetadata path /.well-known/oauth-protected-resource /.well-known/oauth-protected-resource${endpoint.path}
      handle @oauthMetadata {
        header Content-Type "application/json"
        respond `${metadata}` 200
      }

      handle ${endpoint.path} {
        header Cache-Control "no-store"
        reverse_proxy 127.0.0.1:${toString port} {
          flush_interval -1
        }
      }
      handle {
        respond 404
      }
    '';
  };
}
