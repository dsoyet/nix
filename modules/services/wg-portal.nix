{ config, lib, pkgs, ... }:

let
  cfg = config.services.wg-portal-infra;
  unit = "wg-portal.service";
  portal = pkgs.callPackage ../../packages/wg-portal { };
  secret = name: config.sops.placeholder."wg-portal-${name}";
  backupArgs = lib.escapeShellArgs (lib.concatMap (recipient: [ "-r" recipient ]) cfg.backupRecipients);
in
{
  options.services.wg-portal-infra = {
    enable = lib.mkEnableOption "WireGuard Portal infrastructure";
    domain = lib.mkOption { type = lib.types.str; description = "Public HTTPS hostname."; };
    oidcIssuer = lib.mkOption { type = lib.types.str; description = "OpenID Connect issuer URL."; };
    secretFile = lib.mkOption { type = lib.types.path; description = "Host-specific SOPS YAML."; };
    interface = lib.mkOption { type = lib.types.strMatching "[a-zA-Z0-9_-]{1,15}"; default = "wg0"; };
    subnet = lib.mkOption { type = lib.types.strMatching "([0-9]{1,3}\\.){3}[0-9]{1,3}/[1-9][0-9]?"; default = "10.203.47.0/24"; };
    listenPort = lib.mkOption { type = lib.types.port; default = 51820; };
    backupRecipients = lib.mkOption { type = lib.types.nonEmptyListOf lib.types.str; };
  };

  config = lib.mkIf cfg.enable {
    assertions = [{
      assertion = !(builtins.hasAttr cfg.interface config.networking.wireguard.interfaces)
        && !(builtins.hasAttr cfg.interface config.networking.wg-quick.interfaces);
      message = "WireGuard Portal must be the sole owner of its WireGuard interface.";
    }];

    boot.kernelModules = [ "wireguard" ];
    boot.kernel.sysctl."net.ipv4.ip_forward" = 1;
    networking.nftables.enable = true;
    networking.firewall = {
      enable = true;
      filterForward = true;
      allowedUDPPorts = [ cfg.listenPort ];
      extraForwardRules = ''
        iifname "${cfg.interface}" oifname "${cfg.interface}" ip saddr ${cfg.subnet} ip daddr ${cfg.subnet} accept
      '';
    };

    users.users.wg-portal = { isSystemUser = true; group = "wg-portal"; };
    users.groups.wg-portal = { };

    sops.secrets = lib.genAttrs (map (name: "wg-portal-${name}") [
      "admin-password"
      "session-secret"
      "csrf-secret"
      "database-passphrase"
      "oidc-client-secret"
    ]) (name: {
      sopsFile = cfg.secretFile;
      key = lib.removePrefix "wg-portal-" name;
      mode = "0400";
      restartUnits = [ unit ];
    });

    sops.templates."wg-portal-config.yaml" = {
      mode = "0400";
      restartUnits = [ unit ];
      content = builtins.toJSON {
        core = {
          admin_user = "recovery@wgportal.local";
          admin_password = secret "admin-password";
          admin_api_token = "";
          self_provisioning_allowed = false;
          create_default_peer_on_login = false;
          create_default_peer_on_user_creation = false;
          create_default_peer_on_interface_creation = false;
          import_existing = false;
          restore_state = true;
        };
        advanced = {
          start_listen_port = cfg.listenPort;
          start_cidr_v4 = cfg.subnet;
          use_ip_v6 = false;
          api_admin_only = true;
        };
        database = {
          type = "sqlite";
          dsn = "/var/lib/wg-portal/sqlite.db";
          encryption_passphrase = secret "database-passphrase";
        };
        statistics = {
          listening_address = "127.0.0.1:8787";
          use_ping_checks = false;
        };
        auth = {
          oidc = [{
            provider_name = "authelia";
            display_name = "Authelia";
            base_url = cfg.oidcIssuer;
            client_id = "wg-portal";
            client_secret = secret "oidc-client-secret";
            extra_scopes = [ "profile" "email" "groups" ];
            field_map = { user_identifier = "preferred_username"; user_groups = "groups"; };
            allowed_user_groups = [ "owners" ];
            admin_mapping = { admin_group_regex = "^owners$"; admin_value_regex = "a^"; };
            # The IdP authorizes only the named owner. The portal also independently checks the group.
            registration_enabled = true;
            use_pkce = true;
            pkce_method = "S256";
            log_user_info = false;
            log_sensitive_info = false;
          }];
          min_password_length = 32;
          hide_login_form = false;
        };
        web = {
          listening_address = "127.0.0.1:8888";
          external_url = "https://${cfg.domain}";
          session_secret = secret "session-secret";
          csrf_secret = secret "csrf-secret";
          request_logging = false;
        };
      };
    };

    services.caddy.virtualHosts.${cfg.domain} = {
      logFormat = null;
      extraConfig = "reverse_proxy 127.0.0.1:8888";
    };

    systemd.services.wg-portal = {
      description = "WireGuard Portal";
      wantedBy = [ "multi-user.target" ];
      wants = [ "network-online.target" ];
      after = [ "network-online.target" ];
      path = [ pkgs.iproute2 pkgs.wireguard-tools ];
      serviceConfig = {
        ExecStart = lib.getExe portal;
        LoadCredential = "config.yaml:${config.sops.templates."wg-portal-config.yaml".path}";
        Environment = "WG_PORTAL_CONFIG=%d/config.yaml";
        User = "wg-portal";
        Group = "wg-portal";
        StateDirectory = "wg-portal";
        StateDirectoryMode = "0700";
        WorkingDirectory = "/var/lib/wg-portal";
        UMask = "0077";
        Restart = "on-failure";
        RestartSec = 5;
        AmbientCapabilities = [ "CAP_NET_ADMIN" ];
        CapabilityBoundingSet = [ "CAP_NET_ADMIN" ];
        NoNewPrivileges = true;
        PrivateTmp = true;
        PrivateDevices = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        ProtectKernelTunables = true;
        ProtectKernelModules = true;
        ProtectControlGroups = true;
        RestrictSUIDSGID = true;
        RestrictAddressFamilies = [ "AF_UNIX" "AF_INET" "AF_INET6" "AF_NETLINK" ];
      };
    };

    systemd.services.wg-portal-backup = {
      description = "Encrypted WireGuard Portal SQLite backup";
      serviceConfig = {
        Type = "oneshot";
        UMask = "0077";
        RuntimeDirectory = "wg-portal-backup";
        RuntimeDirectoryMode = "0700";
        StateDirectory = "wg-portal-backups";
        StateDirectoryMode = "0700";
        ProtectSystem = "strict";
        ProtectHome = true;
        PrivateDevices = true;
        NoNewPrivileges = true;
      };
      unitConfig.ConditionPathExists = "/var/lib/wg-portal/sqlite.db";
      path = [ pkgs.sqlite pkgs.age pkgs.coreutils ];
      script = ''
        set -eu
        snapshot="$RUNTIME_DIRECTORY/sqlite.db"
        destination="$STATE_DIRECTORY/$(date -u +%Y%m%dT%H%M%SZ).sqlite3.age"
        tmp=$(mktemp "$STATE_DIRECTORY/.incomplete.XXXXXX")
        trap 'rm -f -- "$snapshot" "$tmp"' EXIT
        sqlite3 -readonly /var/lib/wg-portal/sqlite.db '.timeout 10000' ".backup $snapshot"
        test "$(sqlite3 -readonly "$snapshot" 'PRAGMA integrity_check;')" = ok
        age ${backupArgs} -o "$tmp" "$snapshot"
        mv -fT -- "$tmp" "$destination"
      '';
    };
    systemd.timers.wg-portal-backup = {
      wantedBy = [ "timers.target" ];
      timerConfig = { OnCalendar = "daily"; Persistent = true; };
    };
    systemd.tmpfiles.rules = [ "d /var/lib/wg-portal-backups 0700 root root 14d" ];
  };
}
