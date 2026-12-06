{ config, lib, pkgs, inputs, ... }:
let
  upstream = import "${inputs.tianqin-mcp-src}/deploy/package.nix" { inherit pkgs; };
  # Tianqin still imports FastMCP from the v1 SDK. Keep the compatible
  # maintenance package from the same stable nixpkgs input.
  app = upstream.overridePythonAttrs (old: {
    dependencies = map (dep:
      if lib.getName dep == "mcp" then pkgs.python313Packages.mcp_1 else dep
    ) old.dependencies;
  });
  credential = config.sops.secrets.tianqin-json.path;
in {
  # systemd reads this as root and gives only the service its credential copy.
  sops.secrets.tianqin-json = {
    sopsFile = ../../secrets/aliyun.yaml;
    owner = "root";
    group = "root";
    mode = "0400";
    restartUnits = [ "tianqin-mcp.service" ];
  };
  users.groups.tianqin-mcp = {};
  users.users.tianqin-mcp = { isSystemUser = true; group = "tianqin-mcp"; };
  systemd.services.tianqin-mcp = {
    description = "Private read-only Tianqin MCP";
    wantedBy = [ "multi-user.target" ];
    after = [ "network-online.target" "authelia-main.service" ];
    wants = [ "network-online.target" ];
    environment = { PYTHONUNBUFFERED = "1"; TIANQIN_PUBLIC_URL = "https://dsoleaf.top/mcp/tianqin";
      TIANQIN_STATE_DIR = "/var/lib/tianqin-mcp"; OPENBLAS_NUM_THREADS = "1"; OMP_NUM_THREADS = "1"; };
    serviceConfig = {
      ExecStart = "${app}/bin/tianqin-mcp";
      User = "tianqin-mcp"; Group = "tianqin-mcp";
      LoadCredential = "tianqin.json:${credential}";
      Restart = "on-failure"; RestartSec = "10s";
      TimeoutStopSec = "15s";
      StateDirectory = "tianqin-mcp";
      WorkingDirectory = "/var/lib/tianqin-mcp";
      NoNewPrivileges = true;
      PrivateTmp = true;
      ProtectSystem = "strict";
      ProtectHome = true;
      PrivateDevices = true;
      ProtectKernelTunables = true;
      ProtectControlGroups = true;
      RestrictSUIDSGID = true;
      RestrictAddressFamilies = [ "AF_UNIX" "AF_INET" "AF_INET6" ];
      CapabilityBoundingSet = "";
      MemoryMax = "650M";
      CPUQuota = "80%";
      TasksMax = 64;
      UMask = "0077";
    };
  };
  systemd.services.tianqin-mcp-ping = {
    description = "Fixed public MCP connectivity check (no market data or credentials)";
    wantedBy = [ "multi-user.target" ];
    environment = { TIANQIN_PING_ONLY = "1"; PYTHONUNBUFFERED = "1"; };
    serviceConfig = {
      ExecStart = "${app}/bin/tianqin-mcp";
      DynamicUser = true;
      Restart = "on-failure";
      RestartSec = "10s";
      NoNewPrivileges = true;
      PrivateTmp = true;
      ProtectSystem = "strict";
      ProtectHome = true;
      PrivateDevices = true;
      CapabilityBoundingSet = "";
      MemoryMax = "180M";
      TasksMax = 32;
    };
  };
  systemd.services.tianqin-mcp-health = {
    description = "Local Tianqin MCP liveness check";
    serviceConfig = { Type = "oneshot"; DynamicUser = true; };
    after = [ "tianqin-mcp.service" ];
    script = ''${pkgs.curl}/bin/curl --fail --silent --retry 8 --retry-connrefused --retry-delay 2 --retry-max-time 30 --max-time 5 http://127.0.0.1:18765/healthz > /dev/null'';
  };
  systemd.timers.tianqin-mcp-health = {
    wantedBy = [ "timers.target" ];
    timerConfig = { OnBootSec = "2m"; OnUnitActiveSec = "2m"; };
  };
}
