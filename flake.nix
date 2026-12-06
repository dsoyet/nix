{
  description = "Dsoyet NixOS infrastructure";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.11";
    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    disko = {
      url = "github:nix-community/disko/v1.13.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sops-nix = {
      url = "github:Mic92/sops-nix/d797e27c9d03344ffafabb8552549441517b04df";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    wechat-service = {
      url = "github:dsoyet/wechat/8949b5ca1f5a4a215197b3a2739a70cce98de53d";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    tianqin-mcp-src = {
      url = "git+ssh://git@github.com/dsoyet/tianqin-mcp.git?ref=main&rev=5ee764f0f780f7c6b7adfa6cc7e936b9ec94fe1f";
      flake = false;
    };
  };

  outputs = inputs@{ nixpkgs, disko, home-manager, sops-nix, ... }: {
    nixosConfigurations = {
      aliyun = nixpkgs.lib.nixosSystem {
        specialArgs = { inherit inputs; };
        modules = [
          ./hosts/aliyun
          disko.nixosModules.disko
          sops-nix.nixosModules.sops
          home-manager.nixosModules.default
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.users.share = import ./hosts/aliyun/home.nix;
            home-manager.backupFileExtension = "backup";
          }
        ];
      };

      ovh = nixpkgs.lib.nixosSystem {
        modules = [
          ./hosts/ovh
          disko.nixosModules.disko
          sops-nix.nixosModules.sops
        ];
      };
    };
  };
}
