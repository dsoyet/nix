{ lib, pkgs, config, ... }:

let
  cfg = config.services.ibGateway;
  credentials = "/run/ib-gateway-credentials";
  files = lib.filterAttrs (_: path: path != null) {
    inherit (cfg.credentialFiles) username password;
    totp = cfg.credentialFiles.totp;
    vnc-password = if cfg.vnc.enable then cfg.credentialFiles.vncPassword else null;
  };
  totpIbc = import ./ib-gateway-totp { inherit pkgs; };
  vncHook = pkgs.writeTextFile {
    name = "ib-gateway-x11-hooks";
    destination = "/10-vnc.sh";
    executable = true;
    text = ''
      #!/bin/bash
      test -s ${credentials}/vnc-password || exit 1
      exec x11vnc -display "$DISPLAY" -rfbport 5900 -noipv6 \
        -passwdfile ${credentials}/vnc-password -forever -shared -bg -safer
    '';
  };
  usernameHook = pkgs.writeTextFile {
    name = "ib-gateway-login-hooks";
    destination = "/login.sh";
    executable = true;
    text = ''
      #!/bin/bash
      set -eu
      umask 077
      mkdir -p /run/ib-gateway-session/private
      TWS_USERID=$(<${credentials}/username)
      test -n "$TWS_USERID"
      export TWS_USERID
      exec /home/ibgateway/scripts/run.sh "$@"
    '';
  };
in
{
  options.services.ibGateway = {
    enable = lib.mkEnableOption "standalone IB Gateway";
    tradingMode = lib.mkOption { type = lib.types.enum [ "live" "paper" ]; default = "live"; };
    readOnlyApi = lib.mkOption { type = lib.types.bool; default = true; };
    existingSessionAction = lib.mkOption {
      type = lib.types.enum [ "manual" "primary" "primaryoverride" "secondary" ];
      default = "secondary";
      description = "IBC action when an existing IBKR session is detected.";
    };
    listenAddress = lib.mkOption { type = lib.types.enum [ "127.0.0.1" ]; default = "127.0.0.1"; };
    livePort = lib.mkOption { type = lib.types.port; default = 4001; };
    paperPort = lib.mkOption { type = lib.types.port; default = 4002; };
    stateDirectory = lib.mkOption { type = lib.types.str; default = "/var/lib/ib-gateway"; };
    image = lib.mkOption { type = lib.types.str; default = "ghcr.io/gnzsnz/ib-gateway:10.50.1j"; };
    digest = lib.mkOption {
      type = lib.types.strMatching "sha256:[0-9a-f]{64}";
      default = "sha256:46e1254923b14e98e7fae1146b3bb0451e4439d75dabf85cf633f23a29ee324c";
    };
    autoRestartTime = lib.mkOption {
      type = lib.types.nullOr (lib.types.strMatching "([01][0-9]|2[0-3]):[0-5][0-9]");
      default = null;
      description = "Optional daily IBC restart time in UTC.";
    };
    vnc = {
      enable = lib.mkEnableOption "loopback-only VNC";
      listenAddress = lib.mkOption { type = lib.types.enum [ "127.0.0.1" ]; default = "127.0.0.1"; };
      port = lib.mkOption { type = lib.types.port; default = 5900; };
    };
    credentialFiles = {
      username = lib.mkOption { type = lib.types.nullOr lib.types.str; default = null; };
      password = lib.mkOption { type = lib.types.nullOr lib.types.str; default = null; };
      totp = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "Runtime file holding the Mobile Authenticator TOTP URI for IBC.";
      };
      vncPassword = lib.mkOption { type = lib.types.nullOr lib.types.str; default = null; };
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = !cfg.vnc.enable || cfg.credentialFiles.vncPassword != null;
        message = "Loopback VNC requires a runtime password file.";
      }
      {
        assertion = (cfg.credentialFiles.username == null) == (cfg.credentialFiles.password == null);
        message = "Configure both IB Gateway login files or use manual login.";
      }
      {
        assertion = cfg.credentialFiles.totp == null || (
          cfg.credentialFiles.username != null
          && cfg.digest == "sha256:46e1254923b14e98e7fae1146b3bb0451e4439d75dabf85cf633f23a29ee324c"
        );
        message = "IB Gateway TOTP requires login credentials and the image verified with IBC 3.24.2.";
      }
      {
        assertion = lib.all (path: lib.hasPrefix "/" path && !lib.hasPrefix "/nix/store/" path)
          (lib.attrValues files);
        message = "IB Gateway credentials must be absolute runtime paths outside the Nix Store.";
      }
    ];

    users.groups.ib-gateway = { };
    users.users.ib-gateway = {
      isSystemUser = true;
      group = "ib-gateway";
      home = cfg.stateDirectory;
      linger = true;
      autoSubUidGidRange = true;
    };
    systemd.tmpfiles.rules = [
      "d ${cfg.stateDirectory} 0700 ib-gateway ib-gateway -"
      "d ${cfg.stateDirectory}/settings 0700 ib-gateway ib-gateway -"
    ];

    virtualisation.oci-containers.backend = lib.mkDefault "podman";
    virtualisation.oci-containers.containers.ib-gateway = {
      image = "${cfg.image}@${cfg.digest}";
      pull = "missing";
      entrypoint = if cfg.credentialFiles.username != null then "/home/ibgateway/managed-start/login.sh" else null;
      podman.user = "ib-gateway";
      user = "1000:1000";
      ports = [
        (if cfg.tradingMode == "live" then "${cfg.listenAddress}:${toString cfg.livePort}:4003"
         else "${cfg.listenAddress}:${toString cfg.paperPort}:4004")
      ] ++ lib.optional cfg.vnc.enable "${cfg.vnc.listenAddress}:${toString cfg.vnc.port}:5900";
      volumes = [
        "${cfg.stateDirectory}/settings:/home/ibgateway/tws_settings:rw"
      ] ++ lib.optional cfg.vnc.enable "${vncHook}:/home/ibgateway/managed-x:ro"
        ++ lib.optional (cfg.credentialFiles.username != null) "${usernameHook}:/home/ibgateway/managed-start:ro"
        ++ lib.optional (cfg.credentialFiles.totp != null) "${totpIbc}/IBC.jar:/home/ibgateway/ibc/IBC.jar:ro"
        ++ lib.mapAttrsToList (name: path: "${path}:${credentials}/${name}:ro") files;
      extraOptions = [
        "--userns=keep-id:uid=1000,gid=1000"
        "--security-opt=no-new-privileges"
        "--cap-drop=all"
      ] ++ lib.optional (cfg.credentialFiles.username != null)
        "--tmpfs=/run/ib-gateway-session:rw,nosuid,nodev,noexec,mode=1777";
      environment = {
        TRADING_MODE = cfg.tradingMode;
        READ_ONLY_API = if cfg.readOnlyApi then "yes" else "no";
        TWS_SETTINGS_PATH = "/home/ibgateway/tws_settings";
        TIME_ZONE = "Etc/UTC";
        TZ = "Etc/UTC";
        EXISTING_SESSION_DETECTED_ACTION = cfg.existingSessionAction;
        TWOFA_TIMEOUT_ACTION = "exit";
        RELOGIN_AFTER_TWOFA_TIMEOUT = "no";
        TWS_ACCEPT_INCOMING = "accept";
      } // lib.optionalAttrs cfg.vnc.enable {
        X_SCRIPTS = "managed-x";
      } // lib.optionalAttrs (cfg.credentialFiles.username != null) {
        IBC_INI = "/run/ib-gateway-session/private/config.ini";
        TWS_PASSWORD_FILE = "${credentials}/password";
      } // lib.optionalAttrs (cfg.credentialFiles.totp != null) {
        IB_GATEWAY_TOTP_FILE = "${credentials}/totp";
        TWOFA_DEVICE = "Mobile Authenticator";
      } // lib.optionalAttrs (cfg.autoRestartTime != null) {
        AUTO_RESTART_TIME = cfg.autoRestartTime;
      };
    };

    systemd.services.podman-ib-gateway = {
      after = [ "systemd-tmpfiles-setup.service" ];
      unitConfig.StartLimitIntervalSec = 900;
      unitConfig.StartLimitBurst = 3;
      serviceConfig.RestartSec = 60;
      serviceConfig.Restart = lib.mkForce (if cfg.credentialFiles.totp != null then "always" else "on-failure");
    };
  };
}
