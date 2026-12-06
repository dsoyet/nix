{ config, ... }:

let
  portal = config.services.wg-portal-infra;
  authelia = config.services.authelia.instances.main;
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
      ];
    };
  };

  services.authelia.instances.main = {
    settingsFiles = [ config.sops.templates."authelia-oidc-clients.json".path ];
    settings.identity_providers.oidc.authorization_policies.wg-portal-owner = {
      default_policy = "deny";
      rules = [{ policy = "two_factor"; subject = "user:share"; }];
    };
  };
}
