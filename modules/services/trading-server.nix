{ config, lib, pkgs, ... }:

let
  rev = "f6d4f6fb3a97bd0440bca7902ba80bc5c5b28dde";
  source = pkgs.fetchzip {
    url = "https://codeload.github.com/dsoyet/trade/tar.gz/${rev}";
    hash = "sha256-RVf4ecKURj4CgJJsr6vf35M2L9Hlkd2dpB9nJP0XBU4=";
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

  package = (import ../../packages/python-locked { inherit pkgs; }).application {
    name = "trading-server";
    inherit source;
    subdir = "src";
    module = "trading_server.cli";
    manifest = ../../packages/python-locked/server.json;
    lockHash = "cbec3244584f0a07d5b955a47ae1e6d046250562404971ee45a540abd331506a";
  };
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

    serviceConfig = {
      Type = "exec";
      ExecStart = "${package}/bin/trading-server run --config ${configFile}";
      LoadCredential = [
        "binance.json:${config.sops.secrets.trading-server-binance.path}"
        "ib.json:${config.sops.secrets.trading-server-ib.path}"
      ];
      User = "trading-server";
      Group = "trading-server";
      SupplementaryGroups = [ "strategy-channel" ];
      ReadWritePaths = [ "/run/strategy-v1" ];
      StateDirectory = "trading-server";
      StateDirectoryMode = "0700";
      RuntimeDirectory = "trading-orders";
      RuntimeDirectoryMode = "0750";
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
