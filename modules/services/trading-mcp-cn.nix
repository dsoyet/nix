{ lib, pkgs, ... }:

let
  endpoint = import ./trading-mcp-cn-endpoint.nix;
  source = builtins.fetchTarball {
    url = "https://codeload.github.com/dsoyet/mcp/tar.gz/ed7aef1ba261257af0e075cf7fa5ec7c47b0f2cb";
    sha256 = "1a3rx32fjip7qwzynimgglkbwjyqdhf2wjcv0r6ka5qgs64nzq34";
  };
  port = 18865;
  metadata = builtins.toJSON {
    inherit (endpoint) resource;
    authorization_servers = [ endpoint.issuer ];
    scopes_supported = [ endpoint.scope "offline_access" ];
    bearer_methods_supported = [ "header" ];
  };
  settings = (pkgs.formats.toml { }).generate "trading-mcp-cn.toml" {
    server = {
      name = "Shanghai Trading MCP";
      transport = "streamable-http";
      host = "127.0.0.1";
      inherit port;
    };
    rpc = {
      request_address = "tcp://172.21.11.246:4101";
      trusted_private_endpoint = true;
      language = "en_US";
      timezone = "UTC";
    };
    permissions = {
      read_only = true;
      subscribe = true;
      track_trade_history = false;
      allowed_gateways = [ "CTP_LIVE" ];
    };
    oauth = {
      inherit (endpoint) issuer resource;
      audience = endpoint.resource;
      jwks_url = "${endpoint.issuer}/jwks.json";
      client_id = endpoint.clientId;
      access_scope = endpoint.scope;
      read_scope_grants = [ "status:read" "account:read" "position:read" "order:read" "market:read" ];
    };
  };
in
{
  imports = [ "${source}/deploy/nixos/trading-mcp.nix" ];
  services.trading-mcp = {
    enable = true;
    configFile = toString settings;
    inherit port;
  };

  services.authelia.instances.main.settings.identity_providers.oidc = {
    lifespans.custom.mcp-readonly = {
      access_token = lib.mkDefault "1h";
      refresh_token = lib.mkDefault "30d";
      id_token = lib.mkDefault "1h";
    };
    scopes.${endpoint.scope}.claims = [ "preferred_username" ];
    authorization_policies.trading-cn-owner = {
      default_policy = "deny";
      rules = [{ policy = "two_factor"; subject = "user:share"; }];
    };
  };

  services.caddy.virtualHosts.${endpoint.host}.extraConfig = lib.mkBefore ''
    handle /.well-known/oauth-protected-resource${endpoint.path} {
      header Content-Type "application/json"
      respond `${metadata}` 200
    }
    handle ${endpoint.path} {
      rewrite * /mcp
      header Cache-Control "no-store"
      reverse_proxy 127.0.0.1:${toString port} {
        flush_interval -1
      }
    }
  '';
}
