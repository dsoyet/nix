{ config, lib, pkgs, ... }:

let
  endpoint = import ./mail-mcp-endpoint.nix;
  rev = "f2f18e851c3ac09c34bc3fcaf3ab3af863eca4cf";
  source = pkgs.fetchzip {
    url = "https://codeload.github.com/dsoyet/email/tar.gz/${rev}";
    hash = "sha256-sYOHO/QuutdnlYjV2SfLm4N64dKmhUadb2FbWdDrhDg=";
    extension = "tar.gz";
  };
  port = 18867;
  configFile = (pkgs.formats.toml {}).generate "mail-mcp.toml" {
    inherit port;
    state_dir = "/var/lib/mail-mcp";
    accounts_file = "/run/credentials/mail-mcp.service/accounts.json";
    oauth = {
      inherit (endpoint) issuer resource;
      audience = endpoint.resource;
      client_id = endpoint.clientId;
      jwks_url = "${endpoint.issuer}/jwks.json";
      access_scope = "mail:read";
    };
  };
  wheels = builtins.fromJSON (builtins.readFile "${source}/deploy/wheels-linux-x86_64.json");
  wheelInputs = map (wheel: pkgs.fetchurl {
    inherit (wheel) name sha256;
    urls = [
      ("https://mirrors.tuna.tsinghua.edu.cn/pypi/web/" + lib.removePrefix "https://files.pythonhosted.org/" wheel.url)
      wheel.url
    ];
  }) wheels;
  dependencies = pkgs.runCommand "mail-mcp-python-dependencies" {
    nativeBuildInputs = [ pkgs.uv pkgs.python313 ];
  } ''
    mkdir wheels
    ${lib.concatMapStringsSep "\n" (input: "ln -s ${input} wheels/${input.name}") wheelInputs}
    export UV_CACHE_DIR="$TMPDIR/uv"
    uv pip install --offline --no-index --no-deps --python ${lib.getExe pkgs.python313} --target "$out" wheels/*.whl
  '';
  runner = pkgs.writeShellScript "mail-mcp-start" ''
    export PYTHONPATH="${source}/src:${dependencies}"
    exec ${lib.getExe pkgs.python313} -m mail_mcp.server --config ${configFile}
  '';
  oauthResource = builtins.toJSON {
    inherit (endpoint) resource;
    authorization_servers = [ endpoint.issuer ];
    scopes_supported = endpoint.scopes ++ [ "offline_access" ];
    bearer_methods_supported = [ "header" ];
  };
in
{
  services.authelia.instances.main.settings.identity_providers.oidc = {
    scopes = lib.genAttrs endpoint.scopes (scope: {
      claims = lib.optional (scope == "mail:read") "preferred_username";
    });
    claims_policies.mail-mcp.access_token = [ "preferred_username" ];
    authorization_policies.mail-mcp-owner = {
      default_policy = "deny";
      rules = [{ policy = "two_factor"; subject = "user:share"; }];
    };
  };

  sops.secrets = lib.genAttrs [ "mail-accounts" "mail-qq-password" ] (name: {
    sopsFile = ../../secrets/aliyun-mail.json;
    format = "json";
    key = if name == "mail-accounts" then "accounts_json" else "qq_password";
    mode = "0400";
    restartUnits = [ "mail-mcp.service" ];
  });

  users.groups.mail-mcp = {};
  users.users.mail-mcp = { isSystemUser = true; group = "mail-mcp"; };
  systemd.services.mail-mcp = {
    description = "OAuth Mail MCP";
    wantedBy = [ "multi-user.target" ];
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    environment = {
      PYTHONDONTWRITEBYTECODE = "1";
      LD_LIBRARY_PATH = lib.makeLibraryPath [ pkgs.stdenv.cc.cc.lib pkgs.zlib ];
      SSL_CERT_FILE = "/etc/ssl/certs/ca-certificates.crt";
    };
    serviceConfig = {
      Type = "exec";
      User = "mail-mcp";
      Group = "mail-mcp";
      WorkingDirectory = "/var/lib/mail-mcp";
      StateDirectory = "mail-mcp";
      StateDirectoryMode = "0700";
      UMask = "0077";
      ExecStart = runner;
      LoadCredential = [
        "accounts.json:${config.sops.secrets.mail-accounts.path}"
        "qq-password:${config.sops.secrets.mail-qq-password.path}"
      ];
      Restart = "on-failure";
      RestartSec = "5s";
      TimeoutStopSec = "20s";
      NoNewPrivileges = true;
      PrivateTmp = true;
      PrivateDevices = true;
      ProtectHome = true;
      ProtectSystem = "strict";
    };
  };

  services.caddy.virtualHosts.${endpoint.host}.extraConfig = lib.mkBefore ''
    handle /.well-known/oauth-protected-resource${endpoint.path} {
      header Content-Type "application/json"
      respond `${oauthResource}` 200
    }
    handle ${endpoint.path} {
      rewrite * /mcp
      header Cache-Control "no-store"
      reverse_proxy 127.0.0.1:${toString port} {
        flush_interval -1
      }
    }
    handle ${endpoint.path}/files/* {
      uri strip_prefix ${endpoint.path}/files
      rewrite * /mail/download{path}
      header Cache-Control "no-store"
      reverse_proxy 127.0.0.1:${toString port}
    }
  '';
}
