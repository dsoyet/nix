{ config, lib, ... }:

let
  ibLoginSecret = key: {
    sopsFile = ../../secrets/ovh-ib-login.json;
    format = "json";
    inherit key;
    owner = "ib-gateway";
    mode = "0400";
  };
in
{
  imports = [
    (import ../../modules/services/strategy.nix {
      revision = "b1dab36410cc71b547ee386d2a85466147f04941";
      hash = "sha256-B+zCKncxnqSg8Y9zP0lB2MXJMI6eh8xIQ2yGh0sTyNk=";
      site = "sin.dsoleaf.top";
      gateway = "BINANCE_SPOT_LIVE";
      rpcHost = "127.0.0.1";
    })
    ../../modules/common/system.nix
    ../../modules/common/secrets.nix
    ../../modules/services/trading-server.nix
    ../../modules/services/trading-mcp.nix
    ../../modules/services/ib-gateway.nix
    ./hardware-configuration.nix
    ./disk-config.nix
  ];

  system.stateVersion = "26.11";

  services.ibGateway = {
    enable = true;
    tradingMode = "live";
    readOnlyApi = false;
    listenAddress = "127.0.0.1";
    livePort = 4001;
    vnc.enable = true;
    credentialFiles.vncPassword = config.sops.secrets.ib-gateway-vnc-password.path;
    credentialFiles.username = config.sops.secrets.ib-login-username.path;
    credentialFiles.password = config.sops.secrets.ib-login-password.path;
    credentialFiles.totp = config.sops.secrets.ib-login-totp.path;
  };

  sops.secrets.ib-login-username = ibLoginSecret "username";
  sops.secrets.ib-login-password = ibLoginSecret "password";
  sops.secrets.ib-login-totp = ibLoginSecret "totp";

  sops.secrets.ib-gateway-vnc-password = {
    sopsFile = ../../secrets/ovh-ib-gateway.yaml;
    key = "vnc-password";
    mode = "0400";
    owner = "ib-gateway";
    restartUnits = [ "podman-ib-gateway.service" ];
  };

  # This node uses the engine CLI and rootless networking for IB Gateway.
  virtualisation.podman.dns.openFirewall = false;
  systemd.sockets.podman.wantedBy = lib.mkForce [ ];
  systemd.user.sockets.podman.wantedBy = lib.mkForce [ ];

  networking.hostName = "ovh";
  networking.useNetworkd = true;
  networking.useDHCP = lib.mkDefault true;

  services.openssh = {
    openFirewall = true;
    settings = {
      PermitRootLogin = "no";
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
    };
  };
}
