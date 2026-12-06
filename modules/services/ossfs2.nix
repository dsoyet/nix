{ config, pkgs, ... }:

let
  ossfs2 = pkgs.callPackage ../../packages/ossfs2 { };
  credential = config.sops.secrets.ossfs2-config.path;
in
{
  programs.fuse.enable = true;

  sops.secrets.ossfs2-config = {
    sopsFile = ../../secrets/aliyun.yaml;
    owner = "root";
    group = "root";
    mode = "0400";
  };

  # Keep the existing manual mount lifecycle. A secret change does not remount OSS.
  environment.systemPackages = [
    ossfs2
    (pkgs.writeShellApplication {
      name = "mount-aliyun-oss";
      runtimeInputs = [ pkgs.coreutils pkgs.util-linux ];
      text = ''
        if [ "$(id -u)" -ne 0 ]; then
          echo 'Run with sudo' >&2
          exit 1
        fi
        if mountpoint -q /storage; then
          exit 0
        fi
        if [ ! -d /storage ]; then
          install -d -m 0755 -o share -g users /storage
        fi
        exec ${ossfs2}/bin/ossfs2 mount /storage -c ${credential}
      '';
    })
  ];
}
