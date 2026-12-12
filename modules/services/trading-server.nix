{ config, lib, pkgs, ... }:

let
  rev = "b64e314eea2a1faa7bf2e4d305f6cbd321afac1b";
  # Unchanged pyproject.toml and uv.lock. Keep the installed runtime.
  runtimeRev = "207ef88d0a7d504a61e0de6a06b7ba4bd482b929";
  source = pkgs.fetchzip {
    url = "https://codeload.github.com/dsoyet/trade/tar.gz/${rev}";
    hash = "sha256-gALeurBMGxLVjqtIQJ8YODr5N09i6Mkg77oBq3sC1c0=";
    extension = "tar.gz";
  };

  binanceGateway = name: kind: {
    inherit name kind;
    enabled = true;
    auto_connect = true;
    setting_file = "\${CREDENTIALS_DIRECTORY}/binance.json";
  };

  configFile = pkgs.writeText "trading-server.json" (builtins.toJSON {
    mode = "headless";
    runtime = "/var/lib/trading-server/runtime";
    allow_connections = true;
    allow_trading = true;
    strategy_rpc = {
      enabled = true;
      web_review = true;
      execution_enabled = true;
      audience = "sin";
      gateways = [ "BINANCE_SPOT_LIVE" "BINANCE_PORTFOLIO_LIVE" "IB_LIVE" ];
      manager_user = "strategy-web";
      socket = "/run/strategy-v1/trading.sock";
      socket_group = "strategy-channel";
    };
    trusted_network = false;
    order_rpc = {
      socket = "/run/trading-orders/rpc.sock";
      mcp_user = "trading-mcp";
      stop_file = "/run/trading-order-stop";
    };
    market_data = { max_symbols_per_gateway = 16; max_leases = 128; idle_seconds = 30; };
    logging = { level = "INFO"; console = true; };
    rpc = {
      rep = "tcp://127.0.0.1:4101";
      pub = "tcp://127.0.0.1:4102";
    };
    gateways = [
      (binanceGateway "BINANCE_SPOT_LIVE" "binance_spot")
      (binanceGateway "BINANCE_PORTFOLIO_LIVE" "binance_portfolio")
      {
        name = "IB_LIVE";
        kind = "ib";
        enabled = true;
        auto_connect = true;
        setting_file = "\${CREDENTIALS_DIRECTORY}/ib.json";
      }
    ];
  });

  launcher = pkgs.writeShellScript "trading-server-start" ''
    set -eu
    export UV_PROJECT_ENVIRONMENT="$PWD/venvs/${runtimeRev}-${baseNameOf (toString pkgs.python313)}"
    export UV_CACHE_DIR="$CACHE_DIRECTORY/uv"
    export UV_PYTHON_DOWNLOADS=never
    if [ ! -f "$UV_PROJECT_ENVIRONMENT/.ready" ]; then
      ${lib.getExe pkgs.uv} sync --project ${source} --frozen --no-dev \
        --extra binance --extra ib --no-install-project --no-build \
        --python ${lib.getExe pkgs.python313}
      touch "$UV_PROJECT_ENVIRONMENT/.ready"
    fi
    export PYTHONPATH=${source}/src
    exec "$UV_PROJECT_ENVIRONMENT/bin/python" -m trading_server.cli run --config ${configFile}
  '';
in
{
  sops.secrets.trading-server-binance = {
    sopsFile = ../../secrets/ovh-trading.json;
    format = "binary";
    mode = "0400";
    restartUnits = [ "trading-server.service" ];
  };

  sops.secrets.trading-server-ib = {
    sopsFile = ../../secrets/ovh-ib-trading.json;
    format = "binary";
    mode = "0400";
    restartUnits = [ "trading-server.service" ];
  };

  users.groups.trading-server = { };
  users.groups.strategy-channel = {};
  systemd.tmpfiles.rules = [ "d /run/strategy-v1 0750 trading-server strategy-channel -" ];
  users.users.trading-server = {
    isSystemUser = true;
    group = "trading-server";
  };

  systemd.services.trading-server = {
    description = "Binance and Interactive Brokers trading server";
    wantedBy = [ "multi-user.target" ];
    wants = [ "network-online.target" ];
    after = [ "network-online.target" "podman-ib-gateway.service" ];

    environment = {
      PYTHONDONTWRITEBYTECODE = "1";
      LD_LIBRARY_PATH = lib.makeLibraryPath (with pkgs; [
        stdenv.cc.cc.lib glib libglvnd zlib
        fontconfig freetype libx11 libxkbcommon dbus
      ]);
    };

    serviceConfig = {
      Type = "exec";
      ExecStart = launcher;
      LoadCredential = [
        "binance.json:${config.sops.secrets.trading-server-binance.path}"
        "ib.json:${config.sops.secrets.trading-server-ib.path}"
      ];
      User = "trading-server";
      Group = "trading-server";
      SupplementaryGroups = [ "strategy-channel" ];
      ReadWritePaths = [ "/run/strategy-v1" ];
      StateDirectory = [ "trading-server" "trading-server/venvs" ];
      StateDirectoryMode = "0700";
      RuntimeDirectory = "trading-orders";
      RuntimeDirectoryMode = "0750";
      # systemd mounts the state directory noexec by default.
      ExecPaths = [ "/var/lib/trading-server/venvs" ];
      CacheDirectory = "trading-server";
      CacheDirectoryMode = "0700";
      WorkingDirectory = "/var/lib/trading-server";
      UMask = "0077";
      NoNewPrivileges = true;
      PrivateDevices = true;
      PrivateTmp = true;
      ProtectHome = true;
      ProtectSystem = "strict";
      Restart = "on-failure";
      RestartSec = "15s";
    };
  };
}
