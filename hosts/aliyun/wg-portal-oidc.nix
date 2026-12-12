{ config, lib, ... }:

let
  portal = config.services.wg-portal-infra;
  authelia = config.services.authelia.instances.main;
  trading = import ../../modules/services/trading-mcp-endpoint.nix;
  tradingCn = import ../../modules/services/trading-mcp-cn-endpoint.nix;
  mail = import ../../modules/services/mail-mcp-endpoint.nix;
in
{
  sops.secrets.wg-portal-oidc-client-secret-digest = {
    sopsFile = portal.secretFile;
    key = "oidc-client-secret-digest";
    mode = "0400";
    restartUnits = [ "authelia-main.service" ];
  };

  sops.templates."authelia-oidc-clients.json" = {
    owner = authelia.user;
    group = authelia.group;
    mode = "0400";
    restartUnits = [ "authelia-main.service" ];
    # Authelia loads the clients array from a single runtime configuration file.
    content = builtins.toJSON {
      identity_providers.oidc.clients = [
        (import ../../modules/services/tianqin-oidc-client.nix)
        (import ../../modules/services/cloud-oidc-client.nix)
        {
          client_id = mail.clientId;
          client_name = "Mail MCP (ChatGPT)";
          public = true;
          authorization_policy = "mail-mcp-owner";
          claims_policy = "mail-mcp";
          lifespan = "mcp-readonly";
          require_pkce = true;
          pkce_challenge_method = "S256";
          token_endpoint_auth_method = "none";
          redirect_uris = [ "https://chatgpt.com/connector_platform_oauth_redirect" ];
          audience = [ mail.resource ];
          requested_audience_mode = "implicit";
          scopes = [ "openid" "profile" "email" "offline_access" ] ++ mail.scopes;
          grant_types = [ "authorization_code" "refresh_token" ];
          response_types = [ "code" ];
          access_token_signed_response_alg = "RS256";
        }
        {
          client_id = trading.clientId;
          client_name = "OVH Trading MCP (ChatGPT)";
          public = true;
          authorization_policy = "trading-mcp-owner";
          lifespan = "mcp-readonly";
          require_pkce = true;
          pkce_challenge_method = "S256";
          token_endpoint_auth_method = "none";
          redirect_uris = [ "https://chatgpt.com/connector_platform_oauth_redirect" ];
          audience = [ trading.resource ];
          requested_audience_mode = "implicit";
          scopes = [ "openid" "profile" "email" "offline_access" trading.scope ] ++ trading.orderScopes;
          grant_types = [ "authorization_code" "refresh_token" ];
          response_types = [ "code" ];
          access_token_signed_response_alg = "RS256";
        }
        {
          client_id = tradingCn.clientId;
          client_name = "Shanghai Trading MCP (ChatGPT)";
          public = true;
          authorization_policy = "trading-cn-owner";
          lifespan = "mcp-readonly";
          require_pkce = true;
          pkce_challenge_method = "S256";
          token_endpoint_auth_method = "none";
          redirect_uris = [ "https://chatgpt.com/connector_platform_oauth_redirect" ];
          audience = [ tradingCn.resource ];
          requested_audience_mode = "implicit";
          scopes = [ "openid" "profile" "email" "offline_access" tradingCn.scope ]
            ++ lib.optionals (config.services.trading-mcp-cn.tradingPolicyFile != null) tradingCn.orderScopes;
          grant_types = [ "authorization_code" "refresh_token" ];
          response_types = [ "code" ];
          access_token_signed_response_alg = "RS256";
        }
        {
          client_id = "wg-portal";
          client_name = "WireGuard Portal";
          client_secret = config.sops.placeholder.wg-portal-oidc-client-secret-digest;
          public = false;
          authorization_policy = "wg-portal-owner";
          require_pkce = true;
          pkce_challenge_method = "S256";
          token_endpoint_auth_method = "client_secret_basic";
          redirect_uris = [ "https://${portal.domain}/api/v0/auth/login/authelia/callback" ];
          scopes = [ "openid" "profile" "email" "groups" ];
          grant_types = [ "authorization_code" ];
          response_types = [ "code" ];
        }
      ] ++ builtins.fromJSON (builtins.readFile ./strategy-clients.json);
    };
  };

  services.authelia.instances.main = {
    settingsFiles = [ config.sops.templates."authelia-oidc-clients.json".path ];
    settings.identity_providers.oidc.scopes.${trading.scope}.claims = [ "preferred_username" ];
    settings.identity_providers.oidc.scopes.${trading.previewScope}.claims = [ ];
    settings.identity_providers.oidc.scopes."trading:submit".claims = [ ];
    settings.identity_providers.oidc.scopes."trading:cancel".claims = [ ];
    settings.identity_providers.oidc.authorization_policies.trading-mcp-owner = {
      default_policy = "deny";
      rules = [{ policy = "two_factor"; subject = "user:share"; }];
    };
    settings.identity_providers.oidc.authorization_policies.wg-portal-owner = {
      default_policy = "deny";
      rules = [{ policy = "two_factor"; subject = "user:share"; }];
    };
  };
}
