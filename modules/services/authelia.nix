{ config, ... }:

let
  auth = config.services.authelia.instances.main;
  stateDir = "/var/lib/authelia-main";
  secret = name: config.sops.secrets."authelia-${name}".path;
in
{
  sops.secrets = builtins.listToAttrs (map (name: {
    name = "authelia-${name}";
    value = {
      sopsFile = ../../secrets/aliyun.yaml;
      owner = auth.user;
      group = auth.group;
      mode = "0400";
      restartUnits = [ "authelia-main.service" ];
    };
  }) [ "jwt-secret" "session-secret" "storage-key" "users-yaml" "oidc-hmac" "oidc-rsa" ]);

  services.authelia.instances.main = {
    enable = true;
    secrets = {
      jwtSecretFile = secret "jwt-secret";
      sessionSecretFile = secret "session-secret";
      storageEncryptionKeyFile = secret "storage-key";
    };
    settings = {
      theme = "auto";
      log = { level = "info"; format = "text"; };
      server.address = "tcp://127.0.0.1:9091/auth";

      authentication_backend = {
        password_reset.disable = true;
        file = {
          path = secret "users-yaml";
          watch = true;
          password = {
            algorithm = "argon2";
            argon2 = { variant = "argon2id"; memory = 65536; iterations = 3; parallelism = 2; };
          };
        };
      };

      webauthn = {
        disable = false;
        enable_passkey_login = true;
        display_name = "Dsoleaf";
        selection_criteria = { discoverability = "required"; user_verification = "required"; };
      };
      # Keep the usual OTP route available as an optional recovery method.
      totp.issuer = "Dsoleaf";

      session = {
        name = "dsoleaf_session";
        same_site = "lax";
        inactivity = "30 minutes";
        expiration = "12 hours";
        remember_me = "7 days";
        cookies = [{
          domain = "dsoleaf.top";
          authelia_url = "https://dsoleaf.top/auth/";
          default_redirection_url = "https://dsoleaf.top/chuang/";
        }];
      };

      # Authelia is only invoked for protected Caddy routes. Other content stays public.
      # one_factor supports direct Passkey login without experimental 2FA semantics.
      access_control = {
        default_policy = "deny";
        rules = [
          {
            # A dedicated stronger-authentication check. Must precede the general rule.
            # v4.39.20 exposes WebAuthn enrollment only if MFA exists in the authorizer.
            # Ordinary /chuang/ access still permits passwordless Passkey login below.
            domain = "dsoleaf.top";
            resources = [ "^/chuang/security-check(/.*)?$" ];
            subject = [ "user:share" ];
            policy = "two_factor";
          }
          {
            domain = "dsoleaf.top";
            resources = [ "^/chuang(/.*)?$" ];
            subject = [ "user:share" ];
            policy = "one_factor";
          }
        ];
      };
      storage.local.path = "${stateDir}/db.sqlite3";
      # This private file is NOT inside /var/www and is never exposed by Caddy.
      notifier.filesystem.filename = "${stateDir}/notifications.txt";
      regulation = { max_retries = 5; find_time = "2 minutes"; ban_time = "5 minutes"; };
    };
  };

}
