{ lib, ... }:

{
  imports = [
    ../../modules/common/system.nix
    ../../modules/common/secrets.nix
    ./hardware-configuration.nix
    ./disk-config.nix
  ];

  system.stateVersion = "26.11";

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
