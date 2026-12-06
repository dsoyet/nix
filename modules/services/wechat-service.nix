{ config, inputs, lib, pkgs, ... }:

let
  credentialKeys = {
    deepseek = "deepseek";
    trading-api-key = "trading-api-key";
    ops-api-key = "ops-api-key";
  };
  secretName = name: "wechat-${name}";
  settings = (pkgs.formats.toml { }).generate "wechat-service.toml" {
    clients = {
      trading-server = {
        key_file = "trading-api-key";
        permissions = [ "status" "submit" "read" ];
        rate_per_minute = 30;
      };
      ops = {
        key_file = "ops-api-key";
        permissions = [ "status" "submit" "read" ];
        rate_per_minute = 30;
      };
    };
    ai = {
      key_file = "deepseek";
      models = [ "deepseek-flash" ];
    };
  };
in
{
  imports = [ inputs.wechat-service.nixosModules.default ];

  sops.secrets = lib.mapAttrs' (name: key: lib.nameValuePair (secretName name) {
    inherit key;
    sopsFile = ../../secrets/aliyun-wechat.yaml;
    mode = "0400";
    restartUnits = [ "wechat-service.service" ];
  }) credentialKeys;

  services.wechat-service = {
    enable = true;
    listenAddress = "127.0.0.1";
    port = 8765;
    configFile = toString settings;
    credentialFiles = lib.mapAttrs (name: _: config.sops.secrets.${secretName name}.path) credentialKeys;
  };
}
