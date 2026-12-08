{ config, lib, pkgs, ... }:

let
  endpoint = import ./cloud-endpoint.nix;
  rev = "a8c9b0309daf84d5a6f7b42e450c0f9644172f13";
  source = builtins.fetchTarball {
    url = "https://codeload.github.com/dsoyet/cloud/tar.gz/${rev}";
    sha256 = "sha256-osilJeCX3mCKSF4BANpWraADpT3Jj0k8xqOWeM5Zi2U=";
  };
  port = 18868;
  prgPort = 18765;
  cloudServer = pkgs.rustPlatform.buildRustPackage {
    pname = "cloud-server";
    version = builtins.substring 0 12 rev;
    src = "${source}/resource-gateway";
    cargoLock.lockFile = "${source}/resource-gateway/Cargo.lock";
    cargoBuildFlags = [ "--package" "prg-mcp" "--bin" "cloud-server" ];
    cargoTestFlags = [ "--workspace" ];
    postInstall = ''
      test -x "$out/bin/cloud-server"
      test "$(find "$out/bin" -maxdepth 1 -type f -printf '%f\n')" = cloud-server
    '';
  };
in
{
  services.authelia.instances.main.settings.identity_providers.oidc = {
    scopes.${endpoint.scope}.claims = [ "preferred_username" ];
    claims_policies.cloud115-mcp.access_token = [ "preferred_username" ];
    authorization_policies.cloud115-owner = {
      default_policy = "deny";
      rules = [{ policy = "two_factor"; subject = "user:share"; }];
    };
  };

  networking.firewall.interfaces.${config.services.wg-portal-infra.interface}.allowedTCPPorts = [ prgPort ];

  systemd.services.cloud = {
    description = "Cloud115 MCP and PRG";
    wantedBy = [ "multi-user.target" ];
    wants = [ "network-online.target" ];
    after = [ "network-online.target" "wg-portal.service" "authelia-main.service" ];
    environment = {
      CLOUD_HTTP_BIND = "127.0.0.1:${toString port}";
      CLOUD_PRG_BIND = "192.168.64.1:${toString prgPort}";
      CLOUD_PRG_PEERS = "192.168.64.2";
      CLOUD_API_RPS = "10";
    };
    serviceConfig = {
      Type = "exec";
      ExecStart = "${cloudServer}/bin/cloud-server";
      DynamicUser = true;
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
      header Cache-Control "no-store"
      reverse_proxy 127.0.0.1:${toString port}
    }
    handle ${endpoint.path} {
      rewrite * /mcp
      header Cache-Control "no-store"
      reverse_proxy 127.0.0.1:${toString port} {
        header_up Host {upstream_hostport}
        flush_interval -1
      }
    }
  '';
}
