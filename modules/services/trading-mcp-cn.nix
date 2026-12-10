{ config, lib, pkgs, ... }:

let
  endpoint = import ./trading-mcp-cn-endpoint.nix;
  cfg = config.services.trading-mcp-cn;
  trading = cfg.tradingPolicyFile != null;
  source = builtins.fetchTarball {
    url = "https://codeload.github.com/dsoyet/mcp/tar.gz/0b5c605452d933e0192e1664e0c5b86f52a11526";
    sha256 = "12x6cbmgdbpmrqmrf00vf28xg95pp8sfk0w2p3hxv3ppw9cvixmc";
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
      native_qmt_rules = trading;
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
    description = "Host-local TOML containing the authorized QMT accounts and OAuth subjects.";
  };
  options.services.trading-mcp-cn.transactionKeyFile = lib.mkOption {
    type = lib.types.nullOr lib.types.str;
    default = null;
    description = "Host-local 32-byte service credential shared with the trusted CS89 RPC backend.";
  };

  config = {
    assertions = [{
      assertion = trading == (cfg.transactionKeyFile != null);
      message = "Shanghai QMT trading requires both the host-local venue policy and transaction service credential.";
    }];
    services.trading-mcp = {
      enable = true;
      configFile = toString settings;
      inherit port;
    };

    systemd.services.trading-mcp = lib.mkIf trading {
      environment.TRADING_MCP_TRADING_POLICY = "%d/trading-policy.toml";
      environment.TRADING_MCP_TRANSACTION_KEY = "%d/transaction-key";
      serviceConfig.LoadCredential = lib.mkForce [
        "config.toml:${settings}"
        "trading-policy.toml:${cfg.tradingPolicyFile}"
        "transaction-key:${cfg.transactionKeyFile}"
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
