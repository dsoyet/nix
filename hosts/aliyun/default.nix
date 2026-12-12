{ config, lib, pkgs, ... }:

{
  imports = [
    (import ../../modules/services/strategy.nix {
      revision = "b1dab36410cc71b547ee386d2a85466147f04941";
      hash = "sha256-B+zCKncxnqSg8Y9zP0lB2MXJMI6eh8xIQ2yGh0sTyNk=";
      site = "sha.dsoleaf.top";
      gateway = "QMT_JUNZHI_LIVE";
      rpcHost = "172.21.11.246";
    })
    ../../modules/common/system.nix
    ../../modules/common/secrets.nix
    ./hardware-configuration.nix
    ./disk-config.nix
    ../../modules/services/caddy.nix
    ../../modules/services/trading-mcp-cn.nix
    ../../modules/services/mail-mcp.nix
    ../../modules/services/cloud.nix
    ../../modules/services/tianqin-mcp.nix
    ../../modules/services/tianqin-oidc.nix
    ../../modules/services/authelia.nix
    ../../modules/services/wg-portal.nix
    ./wg-portal-oidc.nix
    ../../modules/services/ossfs2.nix
    ../../modules/services/wechat-service.nix
  ];

  system.stateVersion = "26.05";

  services.trading-mcp-cn = {
    tradingPolicyFile = "/etc/trading-mcp-cn/trading-owner.toml";
    transactionKeyFile = "/etc/trading-mcp-cn/transaction.key";
  };

  # --- UEFI 启动 (阿里云使用 UEFI) ---
  boot.loader.systemd-boot.enable = true;

  # --- 网络 ---
  networking.hostName = "aliyun";
  networking.useDHCP = lib.mkDefault true;
  networking.firewall.allowedTCPPorts = [ 22 80 443 22000 ];
  networking.firewall.allowedUDPPorts = [ 22000 ];
  networking.firewall.interfaces.${config.services.wg-portal-infra.interface} = {
    allowedTCPPorts = [ 8384 ];
    allowedUDPPorts = [ 21027 ];
  };

  services.wg-portal-infra = {
    enable = true;
    domain = "wg.dsoleaf.top";
    oidcIssuer = "https://dsoleaf.top/auth";
    secretFile = ../../secrets/aliyun-wg-portal.yaml;
    backupRecipients = [
      "age12msyf655uft3k9v4y4xsj2kz9we6du0zv98kdk89a7lp8y8jw5kqgw4h9m"
      "age18hgpx7kkcjqyuva4gpyrdqy9k4jdaa3uxfllj3lc8e549v34ka8sfhecm4"
    ];
  };

  # --- cloud-init: 磁盘扩容 + 阿里云助手 ---
  services.cloud-init = {
    enable = true;
    config = ''
      # 不碰 hostname, 由 NixOS 声明式管理
      preserve_hostname: true
      # 不碰用户管理
      users:
        - default
      ssh_pwauth: false
      disable_root: false
    '';
  };

  # --- Syncthing ---
  systemd.services.syncthing.serviceConfig.WorkingDirectory = "/var/lib/syncthing";
  services.syncthing = {
    enable = true;
    openDefaultPorts = false;
    guiAddress = "0.0.0.0:8384";
    settings = {
      defaults.folder.path = "/var/lib/syncthing/data";
    };
  };

  # --- SSH 加固 ---
  services.openssh.settings = {
    PermitRootLogin = "prohibit-password";
    PasswordAuthentication = false;
  };

  environment.systemPackages = [ pkgs.zellij ];

  # --- GPG 终端密码输入 ---
  programs.gnupg.agent.pinentryPackage = pkgs.pinentry-curses;
}
