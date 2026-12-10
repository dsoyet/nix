{ config, lib, pkgs, ... }:

let
  endpoint = import ./trading-mcp-cn-endpoint.nix;
  cfg = config.services.trading-mcp-cn;
  trading = cfg.tradingPolicyFile != null;
  source = builtins.fetchTarball {
    url = "https://codeload.github.com/dsoyet/mcp/tar.gz/c1b2c7748ef6d9576d4955335952399695ebab52";
    sha256 = "1zrxqha4l04s48b3y5lxrn5lzadr2iavnpv7d29k8p3qcxqvkz9m";
  };
  port = 18865;
  metadata = builtins.toJSON {
    inherit (endpoint) resource;
    authorization_servers = [ endpoint.issuer ];
    scopes_supported = [ endpoint.scope "offline_access" ] ++ lib.optionals trading endpoint.orderScopes;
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
      read_only = !trading;
      subscribe = true;
      track_trade_history = false;
      allowed_gateways = [ "CTP_LIVE" "QMT_JUNZHI_LIVE" ];
      qmt_read_only_preview = !trading;
      trading_gateways = lib.optionals trading [ "QMT_JUNZHI_LIVE" ];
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
  options.services.trading-mcp-cn.tradingPolicyFile = lib.mkOption {
    type = lib.types.nullOr lib.types.str;
    default = null;
    description = "Host-local TOML containing the authorized QMT accounts, symbols and numeric limits.";
  };

  config = {
    services.trading-mcp = {
      enable = true;
      configFile = toString settings;
      inherit port;
    };

    systemd.services.trading-mcp = lib.mkIf trading {
      environment.TRADING_MCP_TRADING_POLICY = "%d/trading-policy.toml";
      serviceConfig.LoadCredential = lib.mkForce [
        "config.toml:${settings}"
        "trading-policy.toml:${cfg.tradingPolicyFile}"
      ];
    };

    services.authelia.instances.main.settings.identity_providers.oidc = {
      lifespans.custom.mcp-readonly = {
        access_token = lib.mkDefault "1h";
        refresh_token = lib.mkDefault "30d";
        id_token = lib.mkDefault "1h";
      };
      scopes = { ${endpoint.scope}.claims = [ "preferred_username" ]; }
        // lib.optionalAttrs trading (lib.genAttrs endpoint.orderScopes (_: { claims = [ ]; }));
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
  };
}
