{ config, ... }:

{
  services.authelia.instances.main = {
    secrets.oidcHmacSecretFile = config.sops.secrets.authelia-oidc-hmac.path;
    secrets.oidcIssuerPrivateKeyFile = config.sops.secrets.authelia-oidc-rsa.path;
    settings.identity_providers.oidc = {
      enforce_pkce = "always";
      scopes."tianqin:read".claims = [ "preferred_username" ];
      authorization_policies.tianqin-owner = {
        default_policy = "deny";
        rules = [{ policy = "one_factor"; subject = "user:share"; }];
      };
    };
  };
}
